## ERD Overview

This design models the garage workflow as a strict state-machine with an immutable financial ledger, now expressed as **PostgreSQL-native DDL** while preserving the same business logic.

Core design principles:

- Workflow integrity first: transitions are enforced through rule tables and trigger validation.
- Financial integrity first: payment entries are immutable and corrections are additive.
- Cost clarity: purchased and consumed materials are separate ledgers.
- Version-safe pricing: estimate revisions are monotonic and approvals bind to one revision.
- Full traceability: critical actions are auditable with actor and reason metadata.

---

## Entities (PostgreSQL-native SQL-like structure)

```sql
-- =========================================================
-- 0) Extensions and shared helper functions
-- =========================================================

CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE OR REPLACE FUNCTION trg_set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := CURRENT_TIMESTAMP;
  RETURN NEW;
END;
$$;

-- =========================================================
-- 1) Enumerated types
-- =========================================================

CREATE TYPE priority_level AS ENUM ('Emergency', 'High', 'Normal', 'Low');
CREATE TYPE payment_status AS ENUM ('Unpaid', 'Partially Paid', 'Paid');
CREATE TYPE assignment_role AS ENUM ('PRIMARY', 'SUPPORTING');
CREATE TYPE estimate_status AS ENUM ('Draft', 'Submitted', 'Approved', 'Superseded', 'Rejected');
CREATE TYPE approval_status AS ENUM ('Approved', 'Rejected');
CREATE TYPE approval_channel AS ENUM ('InPerson', 'Phone', 'Message', 'Other');
CREATE TYPE change_request_status AS ENUM ('PendingApproval', 'Approved', 'Rejected', 'Cancelled');
CREATE TYPE material_adjustment_type AS ENUM ('RETURN', 'COST_CORRECTION', 'QUANTITY_CORRECTION');
CREATE TYPE qc_result AS ENUM ('Pass', 'Fail');
CREATE TYPE acceptance_result AS ENUM ('Accepted', 'Rejected');
CREATE TYPE rework_category AS ENUM ('Free Warranty Rework', 'Paid Scope Expansion', 'Goodwill Rework');
CREATE TYPE escalation_level AS ENUM ('Alert', 'MandatoryReview');
CREATE TYPE payment_method AS ENUM ('Cash', 'BankTransfer');
CREATE TYPE credit_status AS ENUM ('Open', 'Applied', 'Refunded');
CREATE TYPE debt_state AS ENUM ('Active', 'Overdue', 'Settled', 'Written Off');
CREATE TYPE debt_aging_bucket AS ENUM ('0-7', '8-30', '31-60', '61+');
CREATE TYPE debt_event_type AS ENUM ('Created', 'PaymentApplied', 'CreditApplied', 'Recalculated', 'WriteOff', 'Settled');
CREATE TYPE settlement_type AS ENUM ('CancellationPartial', 'ClosureFinal');
CREATE TYPE prepayment_disposition AS ENUM ('None', 'Refund', 'Credit');
CREATE TYPE queue_event_type AS ENUM ('Queued', 'Dequeued', 'Preempted', 'RescheduleSuggested', 'HighLoadEntered', 'HighLoadExited');
CREATE TYPE action_status AS ENUM ('SUCCESS', 'BLOCKED', 'FAILED');

-- =========================================================
-- 2) Identity & access
-- =========================================================

CREATE TABLE roles (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code VARCHAR(50) NOT NULL UNIQUE,
  name VARCHAR(100) NOT NULL
);

CREATE TABLE users (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  username VARCHAR(100) NOT NULL UNIQUE,
  full_name VARCHAR(150) NOT NULL,
  phone VARCHAR(30),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE user_roles (
  user_id BIGINT NOT NULL REFERENCES users(id),
  role_id BIGINT NOT NULL REFERENCES roles(id),
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  assigned_by BIGINT NOT NULL REFERENCES users(id),
  PRIMARY KEY (user_id, role_id)
);

CREATE TRIGGER users_set_updated_at
BEFORE UPDATE ON users
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

-- =========================================================
-- 3) Master data
-- =========================================================

CREATE TABLE customers (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code VARCHAR(30) NOT NULL UNIQUE,
  name VARCHAR(150) NOT NULL,
  phone VARCHAR(30),
  address VARCHAR(255),
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TRIGGER customers_set_updated_at
BEFORE UPDATE ON customers
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

CREATE TABLE vehicles (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  plate_number VARCHAR(20) NOT NULL UNIQUE,
  vehicle_type VARCHAR(50) NOT NULL,
  model VARCHAR(100),
  details JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE vehicle_customer_history (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  vehicle_id BIGINT NOT NULL REFERENCES vehicles(id),
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  relationship_start TIMESTAMPTZ NOT NULL,
  relationship_end TIMESTAMPTZ,
  note VARCHAR(255),
  confirmed_by BIGINT NOT NULL REFERENCES users(id),
  CHECK (relationship_end IS NULL OR relationship_end >= relationship_start)
);

CREATE INDEX idx_vehicle_history_vehicle ON vehicle_customer_history(vehicle_id);
CREATE INDEX idx_vehicle_history_customer ON vehicle_customer_history(customer_id);

-- =========================================================
-- 4) Workflow configuration
-- =========================================================

CREATE TABLE job_states (
  code VARCHAR(40) PRIMARY KEY,
  is_terminal BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE job_state_transition_rules (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  from_state_code VARCHAR(40) NOT NULL REFERENCES job_states(code),
  to_state_code VARCHAR(40) NOT NULL REFERENCES job_states(code),
  requires_reason BOOLEAN NOT NULL DEFAULT FALSE,
  UNIQUE (from_state_code, to_state_code)
);

CREATE TABLE system_settings (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  setting_key VARCHAR(100) NOT NULL UNIQUE,
  setting_value VARCHAR(255) NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_by BIGINT NOT NULL REFERENCES users(id)
);

CREATE TRIGGER system_settings_set_updated_at
BEFORE UPDATE ON system_settings
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

-- =========================================================
-- 5) Job core
-- =========================================================

CREATE TABLE jobs (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_code VARCHAR(40) NOT NULL UNIQUE,
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  vehicle_id BIGINT NOT NULL REFERENCES vehicles(id),
  complaint TEXT NOT NULL,
  current_state_code VARCHAR(40) NOT NULL REFERENCES job_states(code),
  priority priority_level NOT NULL DEFAULT 'Normal',
  payment_status payment_status NOT NULL DEFAULT 'Unpaid',
  latest_approved_estimate_id BIGINT,
  optimistic_lock_version INT NOT NULL DEFAULT 1,
  created_by BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_jobs_state ON jobs(current_state_code);
CREATE INDEX idx_jobs_priority ON jobs(priority);
CREATE INDEX idx_jobs_customer ON jobs(customer_id);
CREATE INDEX idx_jobs_vehicle ON jobs(vehicle_id);
ALTER TABLE jobs ADD CONSTRAINT uq_jobs_id_customer UNIQUE (id, customer_id);

CREATE TRIGGER jobs_set_updated_at
BEFORE UPDATE ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

CREATE TABLE job_state_history (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  from_state_code VARCHAR(40) REFERENCES job_states(code),
  to_state_code VARCHAR(40) NOT NULL REFERENCES job_states(code),
  transition_reason VARCHAR(255),
  changed_by BIGINT NOT NULL REFERENCES users(id),
  changed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  request_id VARCHAR(64)
);

CREATE INDEX idx_state_history_job ON job_state_history(job_id, changed_at);

CREATE TABLE job_worker_assignments (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  user_id BIGINT NOT NULL REFERENCES users(id),
  role_on_job assignment_role NOT NULL,
  effective_from TIMESTAMPTZ NOT NULL,
  effective_to TIMESTAMPTZ,
  changed_by BIGINT NOT NULL REFERENCES users(id),
  change_reason VARCHAR(255),
  CHECK (effective_to IS NULL OR effective_to >= effective_from)
);

CREATE INDEX idx_assign_job ON job_worker_assignments(job_id);
CREATE INDEX idx_assign_active ON job_worker_assignments(job_id, role_on_job, effective_to);

-- Exactly one active PRIMARY per job (critical).
CREATE UNIQUE INDEX uq_active_primary_worker_per_job
ON job_worker_assignments(job_id)
WHERE role_on_job = 'PRIMARY' AND effective_to IS NULL;

-- =========================================================
-- 6) Estimate versioning
-- =========================================================

CREATE TABLE estimates (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  revision_no INT NOT NULL,
  status estimate_status NOT NULL DEFAULT 'Draft',
  labor_total NUMERIC(18,2) NOT NULL DEFAULT 0,
  material_total NUMERIC(18,2) NOT NULL DEFAULT 0,
  grand_total NUMERIC(18,2) NOT NULL DEFAULT 0,
  is_variable_scope BOOLEAN NOT NULL DEFAULT FALSE,
  created_by BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (job_id, revision_no),
  CHECK (revision_no > 0)
);
ALTER TABLE estimates ADD CONSTRAINT uq_estimates_id_job UNIQUE (id, job_id);

CREATE TABLE estimate_lines (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  estimate_id BIGINT NOT NULL REFERENCES estimates(id) ON DELETE CASCADE,
  line_type VARCHAR(20) NOT NULL CHECK (line_type IN ('LABOR', 'MATERIAL')),
  description VARCHAR(255) NOT NULL,
  quantity NUMERIC(12,3) NOT NULL DEFAULT 1,
  unit_cost NUMERIC(18,2) NOT NULL,
  line_total NUMERIC(18,2) NOT NULL,
  CHECK (quantity >= 0),
  CHECK (unit_cost >= 0),
  CHECK (line_total >= 0)
);

CREATE INDEX idx_estimate_lines_estimate ON estimate_lines(estimate_id);

CREATE TABLE estimate_approvals (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  estimate_id BIGINT NOT NULL,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  customer_id BIGINT NOT NULL,
  approval_status approval_status NOT NULL,
  channel approval_channel NOT NULL,
  approved_by_user_id BIGINT NOT NULL REFERENCES users(id),
  approved_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  note VARCHAR(255),
  is_superseded BOOLEAN NOT NULL DEFAULT FALSE,
  superseded_at TIMESTAMPTZ,
  FOREIGN KEY (estimate_id, job_id) REFERENCES estimates(id, job_id),
  FOREIGN KEY (job_id, customer_id) REFERENCES jobs(id, customer_id)
);

-- Only one active (non-superseded) approval record per estimate.
CREATE UNIQUE INDEX uq_active_approval_per_estimate
ON estimate_approvals(estimate_id)
WHERE is_superseded = FALSE;

-- =========================================================
-- 7) Change requests / emergency override
-- =========================================================

CREATE TABLE change_requests (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  based_on_estimate_id BIGINT NOT NULL,
  revised_estimate_id BIGINT NOT NULL,
  reason TEXT NOT NULL,
  scope_delta TEXT NOT NULL,
  cost_delta NUMERIC(18,2) NOT NULL,
  cost_delta_pct NUMERIC(9,4) NOT NULL,
  significant_change_flag BOOLEAN NOT NULL,
  requires_customer_approval BOOLEAN NOT NULL,
  status change_request_status NOT NULL,
  created_by BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (based_on_estimate_id, job_id) REFERENCES estimates(id, job_id),
  FOREIGN KEY (revised_estimate_id, job_id) REFERENCES estimates(id, job_id)
);

CREATE INDEX idx_change_job ON change_requests(job_id, created_at);

CREATE TABLE emergency_overrides (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  change_request_id BIGINT REFERENCES change_requests(id),
  safety_scope_tag VARCHAR(100) NOT NULL,
  manager_id BIGINT NOT NULL REFERENCES users(id),
  reason TEXT NOT NULL,
  override_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  confirmation_deadline TIMESTAMPTZ NOT NULL,
  postfacto_customer_confirmed_at TIMESTAMPTZ,
  postfacto_note VARCHAR(255),
  CHECK (confirmation_deadline <= override_at + INTERVAL '24 hours')
);

-- =========================================================
-- 8) Execution logging and material ledgers
-- =========================================================

CREATE TABLE work_logs (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  worker_user_id BIGINT NOT NULL REFERENCES users(id),
  description TEXT NOT NULL,
  labor_hours NUMERIC(10,2) NOT NULL DEFAULT 0,
  labor_rate NUMERIC(18,2) NOT NULL DEFAULT 0,
  labor_cost NUMERIC(18,2) NOT NULL DEFAULT 0,
  logged_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  is_finalized BOOLEAN NOT NULL DEFAULT FALSE,
  CHECK (labor_hours >= 0),
  CHECK (labor_rate >= 0),
  CHECK (labor_cost >= 0)
);

CREATE INDEX idx_worklog_job ON work_logs(job_id, logged_at);

CREATE TABLE materials (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  sku VARCHAR(60) UNIQUE,
  name VARCHAR(150) NOT NULL,
  unit VARCHAR(30) NOT NULL
);

CREATE TABLE material_purchase_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  material_id BIGINT NOT NULL REFERENCES materials(id),
  quantity_purchased NUMERIC(12,3) NOT NULL,
  unit_cost NUMERIC(18,2) NOT NULL,
  total_cost NUMERIC(18,2) NOT NULL,
  purchased_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  recorded_by BIGINT NOT NULL REFERENCES users(id),
  CHECK (quantity_purchased >= 0),
  CHECK (unit_cost >= 0),
  CHECK (total_cost >= 0)
);

CREATE INDEX idx_purchase_job_material ON material_purchase_events(job_id, material_id);

CREATE TABLE material_purchase_adjustments (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  purchase_event_id BIGINT NOT NULL REFERENCES material_purchase_events(id),
  adjustment_type material_adjustment_type NOT NULL,
  quantity_delta NUMERIC(12,3) NOT NULL DEFAULT 0,
  amount_delta NUMERIC(18,2) NOT NULL DEFAULT 0,
  reason VARCHAR(255) NOT NULL,
  approved_by BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE material_consumption_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  material_id BIGINT NOT NULL REFERENCES materials(id),
  quantity_consumed NUMERIC(12,3) NOT NULL,
  unit_cost_snapshot NUMERIC(18,2) NOT NULL,
  total_cost NUMERIC(18,2) NOT NULL,
  consumed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  consumed_by BIGINT NOT NULL REFERENCES users(id),
  billable_flag BOOLEAN NOT NULL DEFAULT TRUE,
  note VARCHAR(255),
  CHECK (quantity_consumed >= 0),
  CHECK (unit_cost_snapshot >= 0),
  CHECK (total_cost >= 0)
);

CREATE INDEX idx_consumption_job_material ON material_consumption_events(job_id, material_id);

-- =========================================================
-- 9) QC / acceptance / rework
-- =========================================================

CREATE TABLE qc_checks (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  result qc_result NOT NULL,
  reason_code VARCHAR(100),
  note VARCHAR(255),
  checked_by BIGINT NOT NULL REFERENCES users(id),
  checked_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customer_acceptances (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  result acceptance_result NOT NULL,
  reason_code VARCHAR(100),
  note VARCHAR(255),
  captured_by BIGINT NOT NULL REFERENCES users(id),
  captured_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE rework_cycles (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  cycle_no INT NOT NULL,
  category rework_category NOT NULL,
  reason TEXT NOT NULL,
  owner_user_id BIGINT NOT NULL REFERENCES users(id),
  additional_labor_cost NUMERIC(18,2) NOT NULL DEFAULT 0,
  additional_material_cost NUMERIC(18,2) NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (job_id, cycle_no),
  CHECK (cycle_no > 0),
  CHECK (additional_labor_cost >= 0),
  CHECK (additional_material_cost >= 0)
);

CREATE TABLE rework_escalations (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  rework_cycle_id BIGINT NOT NULL REFERENCES rework_cycles(id),
  escalation_level escalation_level NOT NULL,
  triggered_reason VARCHAR(255) NOT NULL,
  triggered_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  reviewed_by BIGINT REFERENCES users(id),
  reviewed_at TIMESTAMPTZ
);

-- =========================================================
-- 10) Financial ledger / debt / settlement
-- =========================================================

CREATE TABLE invoices (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL UNIQUE REFERENCES jobs(id),
  labor_total NUMERIC(18,2) NOT NULL,
  material_total NUMERIC(18,2) NOT NULL,
  adjustment_total NUMERIC(18,2) NOT NULL DEFAULT 0,
  grand_total NUMERIC(18,2) NOT NULL,
  issued_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  issued_by BIGINT NOT NULL REFERENCES users(id),
  CHECK (grand_total = labor_total + material_total + adjustment_total)
);
ALTER TABLE invoices ADD CONSTRAINT uq_invoices_id_job UNIQUE (id, job_id);

CREATE TABLE payment_transactions (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  invoice_id BIGINT NOT NULL,
  payment_method payment_method NOT NULL,
  amount NUMERIC(18,2) NOT NULL,
  paid_at TIMESTAMPTZ NOT NULL,
  entered_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  entered_by BIGINT NOT NULL REFERENCES users(id),
  backdated_note VARCHAR(255),
  is_adjustment BOOLEAN NOT NULL DEFAULT FALSE,
  reference_txn_id BIGINT REFERENCES payment_transactions(id),
  request_id VARCHAR(64),
  FOREIGN KEY (invoice_id, job_id) REFERENCES invoices(id, job_id),
  CHECK (
    (is_adjustment = FALSE AND reference_txn_id IS NULL)
    OR (is_adjustment = TRUE AND reference_txn_id IS NOT NULL)
  ),
  CHECK (amount > 0)
);

CREATE INDEX idx_payment_job ON payment_transactions(job_id, paid_at);
CREATE UNIQUE INDEX uq_payment_transactions_request_id
ON payment_transactions(request_id)
WHERE request_id IS NOT NULL;

CREATE TABLE customer_credits (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  source_job_id BIGINT NOT NULL REFERENCES jobs(id),
  source_payment_id BIGINT NOT NULL REFERENCES payment_transactions(id),
  amount NUMERIC(18,2) NOT NULL,
  status credit_status NOT NULL DEFAULT 'Open',
  resolved_by BIGINT REFERENCES users(id),
  resolved_at TIMESTAMPTZ,
  note VARCHAR(255),
  CHECK (amount > 0)
);

CREATE TABLE debts (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL UNIQUE REFERENCES jobs(id),
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  principal_amount NUMERIC(18,2) NOT NULL,
  approved_credit_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  paid_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  outstanding_amount NUMERIC(18,2) NOT NULL,
  due_date DATE NOT NULL,
  state debt_state NOT NULL,
  days_overdue INT NOT NULL DEFAULT 0,
  aging_bucket debt_aging_bucket,
  written_off_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  writeoff_reason VARCHAR(255),
  writeoff_approved_by BIGINT REFERENCES users(id),
  last_evaluated_at TIMESTAMPTZ NOT NULL,
  CHECK (principal_amount >= 0),
  CHECK (approved_credit_amount >= 0),
  CHECK (paid_amount >= 0),
  CHECK (written_off_amount >= 0),
  CHECK (days_overdue >= 0),
  CHECK (
    state <> 'Written Off'
    OR (writeoff_reason IS NOT NULL AND writeoff_approved_by IS NOT NULL)
  ),
  CHECK (outstanding_amount >= 0)
);

CREATE INDEX idx_debt_state_due ON debts(state, due_date);

CREATE TABLE debt_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  debt_id BIGINT NOT NULL REFERENCES debts(id),
  event_type debt_event_type NOT NULL,
  amount_delta NUMERIC(18,2) NOT NULL DEFAULT 0,
  previous_state debt_state,
  new_state debt_state NOT NULL,
  note VARCHAR(255),
  actor_id BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_debt_event_debt ON debt_events(debt_id, created_at);

CREATE TABLE job_settlements (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL UNIQUE REFERENCES jobs(id),
  settlement_type settlement_type NOT NULL,
  consumed_labor_cost NUMERIC(18,2) NOT NULL DEFAULT 0,
  consumed_material_cost NUMERIC(18,2) NOT NULL DEFAULT 0,
  payments_received NUMERIC(18,2) NOT NULL DEFAULT 0,
  outstanding_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  refund_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  credit_amount NUMERIC(18,2) NOT NULL DEFAULT 0,
  prepayment_disposition prepayment_disposition NOT NULL DEFAULT 'None',
  approver_id BIGINT NOT NULL REFERENCES users(id),
  approved_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (consumed_labor_cost >= 0),
  CHECK (consumed_material_cost >= 0),
  CHECK (payments_received >= 0),
  CHECK (outstanding_amount >= 0),
  CHECK (refund_amount >= 0),
  CHECK (credit_amount >= 0)
);

-- =========================================================
-- 11) Queue and audit
-- =========================================================

CREATE TABLE queue_events (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL REFERENCES jobs(id),
  event_type queue_event_type NOT NULL,
  impacted_job_id BIGINT REFERENCES jobs(id),
  reason VARCHAR(255),
  actor_id BIGINT NOT NULL REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_queue_event_job ON queue_events(job_id, created_at);

CREATE TABLE audit_logs (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actor_id BIGINT REFERENCES users(id),
  entity_type VARCHAR(60) NOT NULL,
  entity_id BIGINT,
  action_type VARCHAR(80) NOT NULL,
  action_status action_status NOT NULL,
  before_data JSONB,
  after_data JSONB,
  reason VARCHAR(255),
  request_id VARCHAR(64),
  ip_address INET
);

CREATE INDEX idx_audit_entity ON audit_logs(entity_type, entity_id, occurred_at);
CREATE INDEX idx_audit_action ON audit_logs(action_type, occurred_at);

-- =========================================================
-- 12) Cross-table FK completion
-- =========================================================

ALTER TABLE jobs
ADD CONSTRAINT fk_jobs_latest_approved_estimate
FOREIGN KEY (latest_approved_estimate_id) REFERENCES estimates(id);

-- =========================================================
-- 13) Critical trigger samples
-- =========================================================

-- 13.1 Validate state transition map and reason requirement.
CREATE OR REPLACE FUNCTION trg_validate_job_state_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_allowed BOOLEAN;
  v_has_active_primary BOOLEAN;
BEGIN
  IF NEW.current_state_code IS DISTINCT FROM OLD.current_state_code THEN
    IF OLD.current_state_code = 'Closed' THEN
      RAISE EXCEPTION 'Closed jobs are immutable for workflow transitions';
    END IF;

    SELECT TRUE
    INTO v_allowed
    FROM job_state_transition_rules r
    WHERE r.from_state_code = OLD.current_state_code
      AND r.to_state_code = NEW.current_state_code;

    IF COALESCE(v_allowed, FALSE) = FALSE THEN
      RAISE EXCEPTION 'Invalid transition % -> %', OLD.current_state_code, NEW.current_state_code;
    END IF;

    IF NEW.current_state_code = 'In Progress' THEN
      IF NEW.latest_approved_estimate_id IS NULL THEN
        RAISE EXCEPTION 'Cannot enter In Progress without approved estimate';
      END IF;
      SELECT EXISTS (
        SELECT 1
        FROM job_worker_assignments jwa
        WHERE jwa.job_id = NEW.id
          AND jwa.role_on_job = 'PRIMARY'
          AND jwa.effective_to IS NULL
      )
      INTO v_has_active_primary;
      IF COALESCE(v_has_active_primary, FALSE) = FALSE THEN
        RAISE EXCEPTION 'Cannot enter In Progress without active primary worker';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER jobs_validate_transition
BEFORE UPDATE OF current_state_code, latest_approved_estimate_id
ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_validate_job_state_transition();

-- 13.2 Enforce estimate monotonic revision per job.
CREATE OR REPLACE FUNCTION trg_validate_estimate_revision()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_max_revision INT;
BEGIN
  SELECT COALESCE(MAX(e.revision_no), 0)
  INTO v_max_revision
  FROM estimates e
  WHERE e.job_id = NEW.job_id
    AND e.id <> COALESCE(NEW.id, -1);

  IF NEW.revision_no <= v_max_revision THEN
    RAISE EXCEPTION 'revision_no must be monotonically increasing per job';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER estimates_validate_revision
BEFORE INSERT OR UPDATE OF revision_no ON estimates
FOR EACH ROW EXECUTE FUNCTION trg_validate_estimate_revision();

-- 13.3 Payment ledger immutability (no update/delete).
CREATE OR REPLACE FUNCTION trg_prevent_payment_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'payment_transactions rows are immutable; use additive adjustments';
END;
$$;

CREATE TRIGGER payment_transactions_no_update
BEFORE UPDATE ON payment_transactions
FOR EACH ROW EXECUTE FUNCTION trg_prevent_payment_mutation();

CREATE TRIGGER payment_transactions_no_delete
BEFORE DELETE ON payment_transactions
FOR EACH ROW EXECUTE FUNCTION trg_prevent_payment_mutation();

-- 13.4 Debt formula integrity.
CREATE OR REPLACE FUNCTION trg_validate_debt_amount()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_expected NUMERIC(18,2);
BEGIN
  v_expected := NEW.principal_amount - NEW.paid_amount - NEW.approved_credit_amount;
  IF NEW.outstanding_amount <> v_expected THEN
    RAISE EXCEPTION 'Invalid outstanding_amount: expected %, got %', v_expected, NEW.outstanding_amount;
  END IF;
  IF NEW.outstanding_amount < 0 THEN
    RAISE EXCEPTION 'Outstanding amount cannot be negative';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER debts_validate_formula
BEFORE INSERT OR UPDATE ON debts
FOR EACH ROW EXECUTE FUNCTION trg_validate_debt_amount();

CREATE OR REPLACE FUNCTION trg_validate_latest_approved_estimate()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_estimate_job_id BIGINT;
  v_estimate_status estimate_status;
BEGIN
  IF NEW.latest_approved_estimate_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT e.job_id, e.status
  INTO v_estimate_job_id, v_estimate_status
  FROM estimates e
  WHERE e.id = NEW.latest_approved_estimate_id;

  IF v_estimate_job_id IS NULL THEN
    RAISE EXCEPTION 'latest_approved_estimate_id does not exist';
  END IF;

  IF v_estimate_job_id <> NEW.id THEN
    RAISE EXCEPTION 'latest_approved_estimate_id must belong to same job';
  END IF;

  IF v_estimate_status <> 'Approved' THEN
    RAISE EXCEPTION 'latest_approved_estimate_id must reference Approved estimate';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER jobs_validate_latest_approved_estimate
BEFORE INSERT OR UPDATE OF latest_approved_estimate_id
ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_validate_latest_approved_estimate();

-- 13.5 Prevent stale estimate approval (must be latest revision).
CREATE OR REPLACE FUNCTION trg_validate_estimate_approval_latest()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_latest_estimate_id BIGINT;
BEGIN
  SELECT e.id
  INTO v_latest_estimate_id
  FROM estimates e
  WHERE e.job_id = NEW.job_id
  ORDER BY e.revision_no DESC
  LIMIT 1;

  IF NEW.estimate_id <> v_latest_estimate_id THEN
    RAISE EXCEPTION 'Approval must target latest estimate revision';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER estimate_approvals_validate_latest
BEFORE INSERT ON estimate_approvals
FOR EACH ROW EXECUTE FUNCTION trg_validate_estimate_approval_latest();
```

---

## Relationships

- **1-n**
  - `customers` -> `jobs`
  - `vehicles` -> `jobs`
  - `jobs` -> `job_state_history`
  - `jobs` -> `estimates`
  - `estimates` -> `estimate_lines`
  - `jobs` -> `change_requests`
  - `jobs` -> `work_logs`
  - `jobs` -> `material_purchase_events`
  - `jobs` -> `material_consumption_events`
  - `jobs` -> `qc_checks`
  - `jobs` -> `customer_acceptances`
  - `jobs` -> `rework_cycles`
  - `jobs` -> `payment_transactions`
  - `debts` -> `debt_events`
  - `jobs` -> `queue_events`
  - `users` -> many operational tables as actor FK

- **n-n (resolved via bridge/history)**
  - `users` <-> `roles` via `user_roles`
  - `vehicles` <-> `customers` over time via `vehicle_customer_history`
  - `jobs` <-> `users` via `job_worker_assignments`

- **1-1**
  - `jobs` -> `invoices`
  - `jobs` -> `debts`
  - `jobs` -> `job_settlements`

---

## Constraints (Critical)

- Valid transitions only through `job_state_transition_rules`.
- Closed jobs cannot transition state.
- `In Progress` requires approved estimate and primary worker.
- Exactly one active primary worker per job (partial unique index).
- Primary-worker prerequisite is validated from `job_worker_assignments` active `PRIMARY` row.
- Monotonic estimate revisions per job.
- Estimate approval must target latest revision.
- Cross-job financial mismatch is blocked with composite FKs (invoice/estimate scoped by job).
- Payments immutable (no update/delete; additive adjustments only).
- Debt formula always holds:
  - `outstanding = principal - paid - approved_credit`
- Purchased and consumed materials are separate ledgers.
- Financial amounts are non-negative by `CHECK` constraints.
- Unique business identifiers: `job_code`, `customer.code`, `vehicle.plate_number`.

---

## Design Decisions

- PostgreSQL-specific types (`TIMESTAMPTZ`, `JSONB`, `INET`, enum types) are used for production robustness.
- `updated_at` behavior is implemented via reusable trigger function, replacing MySQL `ON UPDATE`.
- High-value business rules are enforced at database layer via indexes/triggers, not only application logic.
- Partial unique indexes are used for constraints that cannot be represented by plain unique constraints.
- Triggers here are practical samples; in production, state changes should go through stored procedures or service transactions that write state history + audit atomically.
