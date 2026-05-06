BEGIN;

-- =========================================================
-- 001_types.sql
-- Extensions, shared helper functions, and enum types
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

COMMIT;
