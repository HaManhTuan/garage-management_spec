## ERD Notes For Backend Pipeline (PostgreSQL)

This document explains business behavior behind the ERD and how database triggers/constraints should be treated in backend integration and CI/CD pipeline.

Primary schema source:

- `_bmad-output/planning-artifacts/erd.md`

---

## 1) Business Invariants (Must Never Break)

- One job = one canonical workflow entity (`jobs.job_code` unique).
- Job state transitions must follow configured transition map only.
- Closed jobs are immutable for workflow state changes.
- A job can enter `In Progress` only when:
  - latest approved estimate exists
  - one active primary worker exists
- Estimate revisions are monotonic per job (`revision_no` strictly increasing).
- Customer approval must target the latest estimate revision.
- Payment ledger is immutable; corrections are additive adjustment rows.
- Debt formula must always hold:
  - `outstanding_amount = principal_amount - paid_amount - approved_credit_amount`
- Purchased materials and consumed materials are different ledgers.
- Final invoice material component is based on consumed/billable data, not purchase ledger.
- Payment-to-invoice and estimate approval/change references are job-scoped via composite FK checks.

---

## 2) Trigger Behavior (What Backend Must Expect)

### 2.1 `trg_set_updated_at`

Used by:

- `users`
- `customers`
- `system_settings`
- `jobs`

Behavior:

- On any `UPDATE`, `updated_at` is overwritten by DB current timestamp.
- Backend should not rely on client-provided `updated_at`.

### 2.2 `trg_validate_job_state_transition`

Used by:

- `jobs` (`BEFORE UPDATE OF current_state_code, latest_approved_estimate_id`)

Behavior:

- Reject transition if current state is `Closed`.
- Reject transition if `(old_state -> new_state)` not in `job_state_transition_rules`.
- For `In Progress`, reject when missing:
  - `latest_approved_estimate_id`
  - an active `PRIMARY` row in `job_worker_assignments` (`effective_to IS NULL`)
- Sample check also expects reason logging workflow for transitions requiring reason.

Backend implication:

- State changes should be performed through one service method/transaction that:
  1. validates optimistic lock,
  2. writes `job_state_history`,
  3. updates `jobs.current_state_code`,
  4. writes `audit_logs`.

### 2.3 `trg_validate_estimate_revision`

Used by:

- `estimates` (`BEFORE INSERT OR UPDATE OF revision_no`)

Behavior:

- Reject if new `revision_no` is not greater than existing max revision for same job.

Backend implication:

- Do not allow manual revision number input from UI.
- Generate revision number in transaction with lock (`FOR UPDATE`) or retry-on-conflict.

### 2.4 `trg_prevent_payment_mutation`

Used by:

- `payment_transactions` (`BEFORE UPDATE`, `BEFORE DELETE`)

Behavior:

- Rejects any update/delete on payment rows.

Backend implication:

- To fix mistakes, create additive adjustment entry (`is_adjustment = true`, `reference_txn_id` set).

### 2.5 `trg_validate_debt_amount`

Used by:

- `debts` (`BEFORE INSERT OR UPDATE`)

Behavior:

- Computes expected outstanding and rejects mismatch.
- Rejects negative outstanding.

Backend implication:

- Always compute debt fields in a deterministic service function before write.
- Prefer one debt update path shared by payment, credit, write-off workflows.

### 2.6 `trg_validate_estimate_approval_latest`

Used by:

- `estimate_approvals` (`BEFORE INSERT`)

Behavior:

- Reject approval if `estimate_id` is not the latest revision of that job.

Backend implication:

- UI/backend should fetch current latest revision before approval submit.
- If rejected, return “approval must target latest revision” and force refresh.

---

## 3) PostgreSQL-Specific Constraints To Preserve

- Partial unique index:
  - `uq_active_primary_worker_per_job`
  - Ensures exactly one active primary assignment (`role_on_job='PRIMARY' AND effective_to IS NULL`) per job.
- Partial unique index:
  - `uq_active_approval_per_estimate`
  - Ensures one non-superseded approval record per estimate.
- Numeric/amount safety:
  - non-negative checks on cost/amount columns.
- Temporal safety:
  - relationship and assignment end times cannot be before start times.
- Strong FK graph:
  - critical entities reference parent records; no soft references in finance core.

---

## 4) Migration Order For CI/CD Pipeline

Recommended migration sequence:

1. Extensions (`btree_gist`) and helper functions.
2. Enum types.
3. Core identity/master tables (`roles`, `users`, `customers`, `vehicles`).
4. Workflow config (`job_states`, `job_state_transition_rules`, `system_settings`).
5. Core domain tables (`jobs`, `job_worker_assignments`, `estimates`, ...).
6. Finance tables (`invoices`, `payment_transactions`, `debts`, `debt_events`, `job_settlements`).
7. Queue + audit tables.
8. Deferred FK additions (e.g. `jobs.latest_approved_estimate_id -> estimates.id`).
9. Indexes (including partial unique indexes).
10. Business triggers (state, estimate, payment immutability, debt, approval latest).
11. Seed static data (`job_states`, default transition rules, default system settings).
12. P0 hardening migration (`005_p0_financial_integrity_hardening.sql`) for composite FKs, payment idempotency, and formula alignment.

---

## 5) Seed Data Required Before Application Start

Mandatory seed:

- `job_states`:
  - `Created`, `Estimated`, `Approved`, `In Progress`, `Pending Internal QC`,
  - `Pending Customer Acceptance`, `Rework`, `Completed`, `Closed`,
  - optional: `On Hold`, `Cancelled`
- `job_state_transition_rules` matching PRD transition matrix.
- `roles` baseline:
  - `OWNER_MANAGER`, `TECHNICIAN`, `RECEPTION`
- `system_settings` defaults:
  - significant cost absolute threshold
  - significant cost percentage threshold
  - rework alert threshold
  - rework mandatory review threshold
  - high-load capacity

---

## 6) Backend Transaction Boundaries (FastAPI)

Implement these as explicit transactional service methods:

- `create_job()`
- `assign_primary_worker()` / `reassign_primary_worker()`
- `create_estimate_revision()`
- `approve_estimate()`
- `submit_change_request()`
- `apply_emergency_override()`
- `transition_job_state()`
- `record_payment()` (and `record_payment_adjustment()`)
- `recalculate_debt()`
- `close_job()` / `cancel_job_with_settlement()`

Each transaction should:

1. lock required rows (`SELECT ... FOR UPDATE` where needed),
2. perform domain validations,
3. write domain row(s),
4. write history/audit row(s),
5. commit once.

---

## 7) Error Contract Suggestions

Map DB exceptions to stable API error codes:

- invalid state transition -> `JOB_STATE_INVALID_TRANSITION`
- closed mutation attempt -> `JOB_STATE_CLOSED_IMMUTABLE`
- missing prerequisites for `In Progress` -> `JOB_IN_PROGRESS_PREREQUISITE_MISSING`
- stale estimate approval -> `ESTIMATE_APPROVAL_STALE_REVISION`
- latest approved estimate mismatch -> `JOB_APPROVED_ESTIMATE_INVALID`
- immutable payment mutation attempt -> `PAYMENT_IMMUTABLE_LEDGER`
- debt formula mismatch -> `DEBT_FORMULA_INCONSISTENT`
- duplicate active primary worker -> `WORKER_PRIMARY_ACTIVE_CONFLICT`

---

## 8) Operational Recommendations

- Enable statement timeout and lock timeout in migration jobs.
- Add migration smoke test in CI:
  - schema up
  - seed
  - run minimal business-flow SQL tests
- Keep triggers versioned in migration files, not patched manually in production.
- Add nightly data integrity checks for:
  - debt formula consistency
  - jobs with invalid current state
  - multiple active primary workers
  - stale `latest_approved_estimate_id`

---

## 9) Final Note

`erd.md` is now PostgreSQL-native and this file is the implementation contract for backend execution.  
If you want, next step is to generate a dedicated `erd-postgres.sql` (pure executable DDL + seed + triggers) and an idempotent migration split for Alembic.
