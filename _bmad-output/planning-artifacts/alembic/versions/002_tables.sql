BEGIN;

-- =========================================================
-- 002_tables.sql
-- Core schema objects: tables, constraints, indexes
-- Requires: 001_types.sql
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

CREATE UNIQUE INDEX uq_active_primary_worker_per_job
ON job_worker_assignments(job_id)
WHERE role_on_job = 'PRIMARY' AND effective_to IS NULL;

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

CREATE UNIQUE INDEX uq_active_approval_per_estimate
ON estimate_approvals(estimate_id)
WHERE is_superseded = FALSE;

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
  amount NUMERIC(18,2) NOT NULL CHECK (amount > 0),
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
  )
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
  amount NUMERIC(18,2) NOT NULL CHECK (amount > 0),
  status credit_status NOT NULL DEFAULT 'Open',
  resolved_by BIGINT REFERENCES users(id),
  resolved_at TIMESTAMPTZ,
  note VARCHAR(255)
);

CREATE TABLE debts (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  job_id BIGINT NOT NULL UNIQUE REFERENCES jobs(id),
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  principal_amount NUMERIC(18,2) NOT NULL CHECK (principal_amount >= 0),
  approved_credit_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (approved_credit_amount >= 0),
  paid_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (paid_amount >= 0),
  outstanding_amount NUMERIC(18,2) NOT NULL CHECK (outstanding_amount >= 0),
  due_date DATE NOT NULL,
  state debt_state NOT NULL,
  days_overdue INT NOT NULL DEFAULT 0 CHECK (days_overdue >= 0),
  aging_bucket debt_aging_bucket,
  written_off_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (written_off_amount >= 0),
  writeoff_reason VARCHAR(255),
  writeoff_approved_by BIGINT REFERENCES users(id),
  last_evaluated_at TIMESTAMPTZ NOT NULL,
  CHECK (
    state <> 'Written Off'
    OR (writeoff_reason IS NOT NULL AND writeoff_approved_by IS NOT NULL)
  )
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
  consumed_labor_cost NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (consumed_labor_cost >= 0),
  consumed_material_cost NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (consumed_material_cost >= 0),
  payments_received NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (payments_received >= 0),
  outstanding_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (outstanding_amount >= 0),
  refund_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (refund_amount >= 0),
  credit_amount NUMERIC(18,2) NOT NULL DEFAULT 0 CHECK (credit_amount >= 0),
  prepayment_disposition prepayment_disposition NOT NULL DEFAULT 'None',
  approver_id BIGINT NOT NULL REFERENCES users(id),
  approved_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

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

ALTER TABLE jobs
ADD CONSTRAINT fk_jobs_latest_approved_estimate
FOREIGN KEY (latest_approved_estimate_id) REFERENCES estimates(id);

COMMIT;
