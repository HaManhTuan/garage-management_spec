# State Machine Specification

## Job States

- `Created`
- `Estimated`
- `Approved`
- `In Progress`
- `Pending Internal QC`
- `Pending Customer Acceptance`
- `Rework`
- `Completed`
- `Closed`
- `On Hold`
- `Cancelled`

## Allowed Transitions

- `Created -> Estimated`
- `Estimated -> Approved`
- `Estimated -> On Hold`
- `Estimated -> Cancelled`
- `Approved -> In Progress`
- `Approved -> On Hold`
- `In Progress -> Pending Internal QC`
- `In Progress -> On Hold`
- `In Progress -> Cancelled`
- `Pending Internal QC -> Pending Customer Acceptance`
- `Pending Internal QC -> Rework`
- `Pending Customer Acceptance -> Completed`
- `Pending Customer Acceptance -> Rework`
- `Rework -> Pending Internal QC`
- `Rework -> On Hold`
- `Rework -> Cancelled`
- `Completed -> Closed`
- `On Hold -> Approved`
- `On Hold -> In Progress` (only when latest approved estimate remains valid)
- `On Hold -> Cancelled`

Any transition outside this list is invalid and must be blocked.

## Transition Rules

### Global Rules

- Transition commands require idempotency `request_id`.
- Transition evaluation must use current persisted state, not client-sent assumed state.
- State change, state history write, and audit write must be atomic.

### Prerequisite Rules

- Entering `In Progress` requires:
  - approved estimate reference on job,
  - one active primary worker assignment.
- Entering `Pending Customer Acceptance` requires latest internal QC pass.
- Entering `Completed` requires customer acceptance result `Accepted`.
- Entering `Closed` requires settlement/payment/debt obligations resolved by policy.

### Hold and Cancellation Rules

- Any transition into `On Hold` requires reason and actor trace.
- `On Hold -> In Progress` is blocked when latest approved estimate is stale/superseded.
- Cancellation after consumed labor/material requires settlement snapshot generation.
- Cancellation with prepayment requires mandatory disposition decision (refund or credit).

### Terminal Rules

- `Closed` is workflow-terminal and immutable for further transitions.
- `Cancelled` is terminal for normal operational progression; financial settlement may still complete through controlled paths.

## Block Conditions

Block transition and audit as `BLOCKED` when:

- requested edge is not in transition rules,
- optimistic lock/version check fails,
- required transition reason is missing,
- required approvals or assignments are missing,
- stale estimate approval detected,
- settlement prerequisites are unmet.

## Edge Cases

### On Hold Handling

- Hold is a pause state, not a bypass state.
- Resume is permitted only through allowed edges and with prerequisite revalidation.

### Cancelled Jobs

- Cancellation preserves financial and operational evidence.
- Partial consumption requires cancellation settlement summary.

### Rework Loops

- `Rework -> Pending Internal QC -> Pending Customer Acceptance -> Rework` loop is valid.
- Escalation alert after configured threshold (default 2 cycles).
- Mandatory managerial review after configured hard threshold (default 3 cycles or high cumulative rework cost).

### Concurrent Transitions

- If two actors request conflicting transitions simultaneously, one commits, the other fails optimistic concurrency check and is rejected.

## Implementation Contract

- Never mutate `jobs.current_state_code` directly outside transition service.
- Always persist:
  - updated state,
  - `job_state_history` row with `request_id`,
  - corresponding `audit_logs` row
    in one transaction.
