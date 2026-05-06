# Development Rules

## MUST FOLLOW

### 1) State Machine Enforcement

- All job lifecycle changes must go through the transition service/API.
- Only allowed edges from transition rules are permitted.
- `Closed` workflow state is immutable.
- Transition command must atomically write state change, state history, and audit log.

### 2) Estimate Version Integrity

- Estimate revisions must be strictly monotonic per job.
- Customer approval must target latest revision only.
- Newer revisions supersede prior approvals and require re-approval before billable progression.
- Stale approval attempts must be rejected and audited.

### 3) Financial Immutability

- `payment_transactions` are append-only and immutable.
- Corrections must be additive adjustment transactions with explicit linkage.
- Invoice totals must derive from actual execution and consumed materials.
- Debt formula must always be valid and non-negative.

### 4) Audit Logging

- Every critical mutation must emit `audit_logs` with:
  - actor,
  - entity,
  - action type,
  - action status (`SUCCESS`, `BLOCKED`, `FAILED`),
  - reason/context where applicable,
  - `request_id` correlation.
- Rejected business operations must still be audited as blocked/failed outcomes.

## FORBIDDEN ACTIONS

- Direct database updates that bypass service/domain logic.
- Any update/delete mutation on payment ledger rows.
- Skipping required approval flows for estimate revisions or significant-cost changes.
- Forcing state changes by writing `jobs.current_state_code` directly.
- Closing a job without validated settlement/debt/prepayment disposition conditions.
- Ignoring concurrency/version conflict checks on mutation endpoints.

## REQUIRED ENGINEERING PRACTICES

- Use transaction boundaries for every business command that spans multiple tables.
- Use row locks and optimistic locking for conflicting mutable aggregates.
- Enforce idempotency using `request_id` for mutation endpoints.
- Preserve historical evidence; never overwrite history rows to "correct" the past.

## PR REVIEW GATES (MANDATORY)

A PR is not mergeable if any change:

- weakens state transition validation,
- bypasses estimate revision/approval constraints,
- introduces mutable payment behavior,
- skips audit log writes for critical commands,
- allows direct repository/service shortcuts around API contracts.
