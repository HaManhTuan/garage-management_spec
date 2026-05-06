BEGIN;

-- =========================================================
-- 005_p0_financial_integrity_hardening.sql
-- P0 hardening after architecture review:
-- - remove split-brain primary worker source
-- - enforce cross-table same-job integrity
-- - enforce debt formula semantics from PRD
-- - add payment idempotency and adjustment shape constraints
-- =========================================================

-- 1) Remove dual source of truth for primary worker ownership.
ALTER TABLE jobs
  DROP COLUMN IF EXISTS primary_worker_user_id;

-- 2) Add composite uniqueness for scoped FKs.
ALTER TABLE jobs
  ADD CONSTRAINT uq_jobs_id_customer UNIQUE (id, customer_id);

ALTER TABLE estimates
  ADD CONSTRAINT uq_estimates_id_job UNIQUE (id, job_id);

ALTER TABLE invoices
  ADD CONSTRAINT uq_invoices_id_job UNIQUE (id, job_id);

-- 3) Estimate approval scoped integrity.
ALTER TABLE estimate_approvals
  DROP CONSTRAINT IF EXISTS estimate_approvals_estimate_id_fkey,
  DROP CONSTRAINT IF EXISTS estimate_approvals_customer_id_fkey;

ALTER TABLE estimate_approvals
  ADD CONSTRAINT fk_estimate_approvals_estimate_job
    FOREIGN KEY (estimate_id, job_id) REFERENCES estimates(id, job_id),
  ADD CONSTRAINT fk_estimate_approvals_job_customer
    FOREIGN KEY (job_id, customer_id) REFERENCES jobs(id, customer_id);

-- 4) Change request scoped integrity.
ALTER TABLE change_requests
  DROP CONSTRAINT IF EXISTS change_requests_based_on_estimate_id_fkey,
  DROP CONSTRAINT IF EXISTS change_requests_revised_estimate_id_fkey;

ALTER TABLE change_requests
  ADD CONSTRAINT fk_change_requests_based_estimate_job
    FOREIGN KEY (based_on_estimate_id, job_id) REFERENCES estimates(id, job_id),
  ADD CONSTRAINT fk_change_requests_revised_estimate_job
    FOREIGN KEY (revised_estimate_id, job_id) REFERENCES estimates(id, job_id);

-- 5) Invoice-payment same-job integrity + idempotency support.
ALTER TABLE payment_transactions
  DROP CONSTRAINT IF EXISTS payment_transactions_invoice_id_fkey;

ALTER TABLE payment_transactions
  ADD CONSTRAINT fk_payment_transactions_invoice_job
    FOREIGN KEY (invoice_id, job_id) REFERENCES invoices(id, job_id);

ALTER TABLE payment_transactions
  ADD COLUMN IF NOT EXISTS request_id VARCHAR(64);

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_transactions_request_id
ON payment_transactions(request_id)
WHERE request_id IS NOT NULL;

ALTER TABLE payment_transactions
  ADD CONSTRAINT ck_payment_transactions_adjustment_reference
  CHECK (
    (is_adjustment = FALSE AND reference_txn_id IS NULL)
    OR (is_adjustment = TRUE AND reference_txn_id IS NOT NULL)
  );

-- 6) Invoice arithmetic invariant.
ALTER TABLE invoices
  ADD CONSTRAINT ck_invoices_grand_total_math
  CHECK (grand_total = labor_total + material_total + adjustment_total);

-- 7) Debt write-off fields required when written off.
ALTER TABLE debts
  ADD CONSTRAINT ck_debts_writtenoff_metadata
  CHECK (
    state <> 'Written Off'
    OR (writeoff_reason IS NOT NULL AND writeoff_approved_by IS NOT NULL)
  );

-- 8) Align debt formula trigger to PRD definition:
-- outstanding = principal - paid - approved_credit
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

-- 9) Validate latest approved estimate semantics at DB layer.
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

DROP TRIGGER IF EXISTS jobs_validate_latest_approved_estimate ON jobs;
CREATE TRIGGER jobs_validate_latest_approved_estimate
BEFORE INSERT OR UPDATE OF latest_approved_estimate_id
ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_validate_latest_approved_estimate();

-- 10) Update state transition guard to rely on active PRIMARY assignment.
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

DROP TRIGGER IF EXISTS jobs_validate_transition ON jobs;
CREATE TRIGGER jobs_validate_transition
BEFORE UPDATE OF current_state_code, latest_approved_estimate_id
ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_validate_job_state_transition();

COMMIT;
