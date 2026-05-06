# API Usage Guide

## API Modules

### Job

- Create Job
- Transition Job State
- Upsert Worker Assignment

### Estimate

- Create Estimate Revision
- Approve Estimate Revision
- Submit Change Request and Approval Action

### Execution

- Start Execution
- Create Work Log Entry
- Finalize Work Log Entry
- Record Material Purchase
- Record Material Consumption
- Resolve Material Discrepancy

### QC

- Submit Internal QC Result
- Submit Customer Acceptance Result
- Create Rework Cycle

### Payment

- Record Payment Transaction
- Finalize Settlement and Close Job

### Debt

- Write Off Debt

## End-to-End API Flows

### Flow A: Standard Job Completion

1. Create Job
2. Create Estimate Revision
3. Approve Estimate Revision
4. Upsert Worker Assignment (active primary required)
5. Start Execution
6. Create/Finalize Work Log Entry
7. Record Material Consumption
8. Submit Internal QC Result (`Pass`)
9. Submit Customer Acceptance Result (`Accepted`)
10. Finalize Settlement and Close Job

### Flow B: Mid-Execution Scope Increase

1. Existing approved estimate and active execution
2. Create Estimate Revision (new revision)
3. Submit Change Request and Approval Action
4. If significant increase, capture customer re-approval before billable progression
5. Continue execution only within approved/safety-override constraints

### Flow C: Partial Payment with Debt

1. Finalize settlement to produce payable total
2. Record Payment Transaction (partial amount)
3. Debt record is created/updated with due date and state
4. Additional payments reduce outstanding
5. Optional write-off via manager-authorized endpoint and reason

## Cross-Cutting Request Rules

- Send `request_id` for all mutation calls (idempotency and audit correlation).
- Include concurrency token/version where endpoint requires optimistic locking.
- Never call internal database directly from client/UI.
- Treat 409/422 validation and conflict errors as business-rule responses, not transport failures.

## Common Mistakes to Avoid

- Attempting invalid state transitions (must follow state machine map).
- Starting execution without both approved estimate and active primary worker.
- Approving a stale estimate revision after newer revision exists.
- Modifying payment records in place (immutable ledger; use adjustment transaction).
- Billing purchased-but-unused materials as consumed by default.
- Closing cancelled jobs without settlement/prepayment disposition completion.
- Skipping QC pass before customer acceptance.

## API Boundary Guarantees

- Workflow validity and transition eligibility are enforced server-side.
- Estimate, approval, and financial consistency are validated server-side.
- Every mutation is auditable with actor, action, status, reason, and `request_id`.
