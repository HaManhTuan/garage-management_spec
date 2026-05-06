# Concurrency & Data Integrity Guide

## Optimistic Locking Strategy

- Jobs use `optimistic_lock_version` as the primary aggregate concurrency token.
- Mutation commands include expected version in update predicate.
- On version mismatch:
  - reject command as conflict,
  - return deterministic conflict error,
  - write audit entry with `BLOCKED` status.

## Transaction Boundaries

Each business command must wrap all related writes in one database transaction.

Examples:

- State transition:
  - lock job row,
  - validate transition and prerequisites,
  - update `jobs.current_state_code` + version,
  - insert `job_state_history`,
  - insert `audit_logs`.

- Estimate approval:
  - validate latest revision,
  - insert approval,
  - update estimate/job references as required,
  - supersede prior active approval,
  - insert audit.

- Payment application:
  - insert immutable payment transaction,
  - recalculate debt,
  - insert debt event,
  - update job payment status,
  - insert audit.

## Row Locking Strategy

- Use `SELECT ... FOR UPDATE` for:
  - target `jobs` row during transitions,
  - active assignment rows during primary reassignment,
  - debt row during payment/write-off processing,
  - relevant settlement row during closure.

- Lock order must be consistent across services:
  1. `jobs`
  2. estimate/assignment/debt/settlement child rows
  3. history/audit append rows

This prevents deadlock cycles in high-concurrency scenarios.

## Idempotency Rules

- All mutation APIs require client-provided `request_id`.
- `request_id` must be unique for logically identical command attempts.
- Replay with same payload and `request_id` must return existing success result.
- Replay with different payload and same `request_id` must be rejected as idempotency conflict.
- Unique index protections (for example payment request uniqueness) must backstop API-level logic.

## Race Condition Handling

### Concurrent State Transition Requests

- First committed transition wins.
- Subsequent stale command fails version check.
- Losing request is audited as blocked conflict.

### Concurrent Estimate Revision and Approval

- Approval checks latest revision at write time, not read time.
- If a newer revision appears before approval commit, stale approval is rejected.

### Concurrent Worker Assignment Changes

- Active primary uniqueness prevents multiple active primaries.
- Reassignment uses lock + effective interval update + insert in one transaction.

### Concurrent Payments

- Payments append as independent immutable rows.
- Debt recalculation and state update are serialized by debt-row locking.

## Conflict Scenarios and Correct Outcomes

### Scenario 1: Two users move job to different next states

- Outcome: exactly one state transition succeeds.
- Required behavior: optimistic lock failure for loser, with blocked audit.

### Scenario 2: Customer approves estimate while manager creates new revision

- Outcome: approval accepted only if targeted revision remains latest at commit.
- Required behavior: stale approval rejection if superseded.

### Scenario 3: Two workers both assigned as primary simultaneously

- Outcome: database unique partial index blocks second active primary.
- Required behavior: service retries or returns conflict with clear error.

### Scenario 4: Payment correction needed after wrong amount entry

- Outcome: original transaction preserved.
- Required behavior: add reversing/adjustment transaction; never update original row.

## Non-Negotiable Integrity Guarantees

- No invalid workflow transitions.
- No mutable financial history.
- No stale estimate approval acceptance.
- No debt amount drift outside formula.
- No silent conflict overrides.
