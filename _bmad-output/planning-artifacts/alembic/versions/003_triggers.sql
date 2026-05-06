BEGIN;

-- =========================================================
-- 003_triggers.sql
-- Trigger attachments and business-rule trigger functions
-- Requires: 001_types.sql, 002_tables.sql
-- =========================================================

-- updated_at triggers
CREATE TRIGGER users_set_updated_at
BEFORE UPDATE ON users
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

CREATE TRIGGER customers_set_updated_at
BEFORE UPDATE ON customers
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

CREATE TRIGGER system_settings_set_updated_at
BEFORE UPDATE ON system_settings
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

CREATE TRIGGER jobs_set_updated_at
BEFORE UPDATE ON jobs
FOR EACH ROW EXECUTE FUNCTION trg_set_updated_at();

-- state transition validation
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

-- estimate monotonic revision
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

-- payment immutability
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

-- debt formula integrity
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

-- latest approved estimate must be approved and same-job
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

-- stale approval prevention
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

COMMIT;
