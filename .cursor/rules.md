# Cursor / IDE AI Rules

## Coding Conventions

- Prefer small, testable service functions with explicit domain boundaries.
- Keep write paths transactional and idempotent.
- Use descriptive names aligned with domain language (`job`, `estimate`, `rework`, `settlement`, `debt`).
- Avoid hidden side effects; document command handlers and invariants in code comments when non-obvious.
- Keep API contracts backward compatible unless a versioned breaking change is intentional.

## System Invariants (Must Not Break)

- Only allowed state transitions may occur.
- `Closed` workflow state is immutable.
- Entering `In Progress` requires approved estimate and active primary worker.
- Estimate revisions are monotonic per job.
- Estimate approval must target latest revision.
- Payment ledger is immutable (no update/delete on payment rows).
- Debt formula remains exact and non-negative.
- Purchased and consumed material ledgers remain distinct.
- Audit logs must exist for all critical command outcomes.

## API-First Development

- Implement business mutations through service/API handlers only.
- Do not let UI or scripts write domain tables directly.
- Require and propagate `request_id` for all mutation endpoints.
- Validate and surface conflict/business-rule errors explicitly (do not silently recover by skipping constraints).

## Database Constraints Awareness

- Respect composite and foreign-key scoping across job-linked records.
- Respect partial unique indexes (for example active primary assignment constraints).
- Respect trigger-enforced safeguards (transition validity, revision freshness, payment immutability, debt formula).
- Any migration that changes invariant-related schema must include equivalent or stronger integrity enforcement.

## Review Checklist for AI-Generated Changes

- Does this change preserve state machine integrity?
- Does this change preserve estimate version and approval correctness?
- Does this change preserve immutable financial history?
- Does this change preserve audit completeness?
- Does this change remain idempotent and concurrency-safe under retries and parallel requests?
