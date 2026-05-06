# API Specification

## Module: Payments & Debt

### Endpoint: Record Payment Transaction
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/payments`
- Description: Append immutable payment ledger transaction and recompute debt.

#### Request Schema (JSON)
```json
{
  "invoice_id": "integer, required",
  "payment_method": "string, required, enum: Cash|BankTransfer",
  "amount": "number, required",
  "paid_at": "datetime, required",
  "backdated_note": "string, required when paid_at < now by policy",
  "entered_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "payment_transaction_id": 9901,
  "job_id": 1001,
  "amount": 2000000,
  "cumulative_paid_amount": 3200000,
  "payment_status": "Partially Paid",
  "debt_state": "Active"
}
```

#### Validation Rules
- `amount > 0`.
- No update/delete operations allowed after insert (immutability).
- Partial payment auto-creates or updates debt with default due date = 30 days if missing.

#### State Transition Rules (if applicable)
- No direct job lifecycle state transition.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid payment fields.
- `409_OVERPAYMENT_DETECTED`: Payment exceeds payable amount without credit handling.
- `403_FORBIDDEN`: Unauthorized financial actor.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.

### Endpoint: Write Off Debt
- HTTP Method: `POST`
- URL: `/api/v1/debts/{debt_id}/write-off`
- Description: Mark uncollectible debt as written off with manager authorization.

#### Request Schema (JSON)
```json
{
  "writeoff_reason": "string, required",
  "written_off_amount": "number, required",
  "approved_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "debt_id": 401,
  "state": "Written Off",
  "written_off_amount": 1800000,
  "approved_by": 9,
  "updated_at": "2026-05-06T13:10:00Z"
}
```

#### Validation Rules
- Only authorized manager/owner roles may write off debt.
- `writeoff_reason` and approver are mandatory.
- `written_off_amount` cannot exceed outstanding amount.

#### State Transition Rules (if applicable)
- Allowed debt transitions: `Active|Overdue -> Written Off`.

#### Error Cases
- `403_FORBIDDEN`: Actor lacks write-off permission.
- `422_INVALID_WRITE_OFF_AMOUNT`: Amount exceeds outstanding.
- `400_VALIDATION_ERROR`: Missing reason or approver.
- `404_DEBT_NOT_FOUND`: Invalid debt id.

### Endpoint: Finalize Settlement and Close Job
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/settlements/finalize`
- Description: Finalize settlement snapshot and close completed/cancelled jobs.

#### Request Schema (JSON)
```json
{
  "settlement_type": "string, required, enum: CancellationPartial|ClosureFinal",
  "prepayment_disposition": "string, required, enum: None|Refund|Credit",
  "refund_amount": "number, optional",
  "credit_amount": "number, optional",
  "approver_id": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "settlement_id": 501,
  "consumed_labor_cost": 2600000,
  "consumed_material_cost": 1900000,
  "payments_received": 3200000,
  "outstanding_amount": 1300000,
  "job_state": "Closed"
}
```

#### Validation Rules
- Cancellation after consumption requires generated settlement snapshot.
- If prepayment exists, refund-or-credit disposition is mandatory before closure.
- Closure requires financial consistency checks and discrepancy-free material ledger.

#### State Transition Rules (if applicable)
- `Completed -> Closed` only.
- `Cancelled -> Closed` allowed only after mandatory settlement conditions pass.

#### Error Cases
- `422_PREPAYMENT_DISPOSITION_REQUIRED`: Missing refund/credit decision.
- `422_FINANCIAL_INTEGRITY_FAILED`: Settlement totals inconsistent.
- `409_INVALID_TRANSITION`: Close requested from invalid state.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
