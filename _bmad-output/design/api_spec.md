# API Specification

## Module: Job Management

### Endpoint: Create Job
- HTTP Method: `POST`
- URL: `/api/v1/jobs`
- Description: Create a repair job and set initial lifecycle state.

#### Request Schema (JSON)
```json
{
  "customer_id": "integer, required",
  "vehicle_id": "integer, required",
  "complaint": "string, required",
  "priority": "string, optional, enum: Emergency|High|Normal|Low",
  "created_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "job_code": "JOB-20260506-0001",
  "state": "Created",
  "optimistic_lock_version": 1,
  "created_at": "2026-05-06T11:34:00Z"
}
```

#### Validation Rules
- `customer_id`, `vehicle_id`, `complaint`, `created_by`, `request_id` are required.
- `priority` defaults to `Normal` when omitted.
- `request_id` must be unique for idempotent command replay.

#### State Transition Rules (if applicable)
- New jobs always start at `Created`.

#### Error Cases
- `400_VALIDATION_ERROR`: Missing or invalid fields.
- `404_CUSTOMER_OR_VEHICLE_NOT_FOUND`: Invalid master-data references.
- `409_DUPLICATE_REQUEST`: Reused `request_id` with different payload.
- `403_FORBIDDEN`: Actor lacks create permission.

### Endpoint: Transition Job State
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/state-transitions`
- Description: Execute a controlled lifecycle transition with optimistic locking.

#### Request Schema (JSON)
```json
{
  "to_state": "string, required",
  "reason": "string, optional",
  "actor_id": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "from_state": "Approved",
  "to_state": "In Progress",
  "optimistic_lock_version": 7,
  "transitioned_at": "2026-05-06T11:49:11Z"
}
```

#### Validation Rules
- `to_state`, `actor_id`, `expected_version`, `request_id` are required.
- `reason` is required for transitions configured with `requires_reason`.
- `expected_version` must match current job version.

#### State Transition Rules (if applicable)
- Allowed transitions only:
  - `Created -> Estimated`
  - `Estimated -> Approved|On Hold|Cancelled`
  - `Approved -> In Progress|On Hold`
  - `In Progress -> Pending Internal QC|On Hold|Cancelled`
  - `Pending Internal QC -> Pending Customer Acceptance|Rework`
  - `Pending Customer Acceptance -> Completed|Rework`
  - `Rework -> Pending Internal QC|On Hold|Cancelled`
  - `Completed -> Closed`
  - `On Hold -> Approved|In Progress|Cancelled`
- `In Progress` requires latest approved estimate and one active primary worker.
- `Closed` is immutable for workflow transitions.

#### Error Cases
- `409_INVALID_TRANSITION`: Requested path not allowed.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `422_PRECONDITION_FAILED`: Missing estimate/assignment/required reason.
- `423_CLOSED_IMMUTABLE`: Transition requested from `Closed`.
- `403_FORBIDDEN`: Actor lacks role permission.

### Endpoint: Upsert Worker Assignment
- HTTP Method: `PUT`
- URL: `/api/v1/jobs/{job_id}/assignments`
- Description: Maintain exactly one active primary worker and optional supporting workers.

#### Request Schema (JSON)
```json
{
  "primary_worker_id": "integer, required",
  "supporting_worker_ids": "integer[], optional",
  "change_reason": "string, required",
  "actor_id": "integer, required",
  "expected_version": "integer, required",
  "effective_from": "datetime, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "active_primary_worker_id": 28,
  "supporting_worker_ids": [31, 33],
  "assignment_timeline_updated": true,
  "optimistic_lock_version": 5
}
```

#### Validation Rules
- `primary_worker_id`, `change_reason`, `actor_id`, `expected_version`, `effective_from`, `request_id` are required.
- Primary worker cannot appear in `supporting_worker_ids`.
- Active primary uniqueness must hold at commit time.

#### State Transition Rules (if applicable)
- No state change.
- Primary assignment is mandatory before transition to `In Progress`.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid worker set.
- `404_JOB_OR_WORKER_NOT_FOUND`: Invalid references.
- `409_PRIMARY_CONFLICT`: Concurrent assignment violated unique active primary rule.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `403_FORBIDDEN`: Actor lacks assignment permission.

## Module: Customer & Vehicle

### Endpoint: Create or Update Customer
- HTTP Method: `PUT`
- URL: `/api/v1/customers/{customer_id}`
- Description: Upsert customer profile for intake and history linkage.

#### Request Schema (JSON)
```json
{
  "name": "string, required",
  "phone": "string, optional",
  "address": "string, optional",
  "notes": "string, optional",
  "actor_id": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "customer_id": 501,
  "code": "CUS-000501",
  "name": "Nguyen Van A",
  "phone": "0901234567",
  "updated_at": "2026-05-06T11:35:00Z"
}
```

#### Validation Rules
- `name`, `actor_id`, `request_id` are required.
- `phone` can be empty for temporary intake but flagged for follow-up.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid profile data.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.
- `403_FORBIDDEN`: Missing customer-management permission.

### Endpoint: Create or Update Vehicle and Customer Link Confirmation
- HTTP Method: `PUT`
- URL: `/api/v1/vehicles/{plate_number}`
- Description: Upsert vehicle record and confirm customer ownership link when needed.

#### Request Schema (JSON)
```json
{
  "vehicle_type": "string, required",
  "model": "string, optional",
  "details": "object, optional",
  "customer_id": "integer, required",
  "ownership_note": "string, optional",
  "confirmed_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "vehicle_id": 903,
  "plate_number": "51C-12345",
  "customer_id": 501,
  "ownership_confirmation_required": false,
  "updated_at": "2026-05-06T11:36:00Z"
}
```

#### Validation Rules
- `vehicle_type`, `customer_id`, `confirmed_by`, `request_id` are required.
- Existing plate linked to another customer requires explicit confirmation record.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `400_VALIDATION_ERROR`: Missing/invalid vehicle data.
- `409_PLATE_OWNERSHIP_CONFLICT`: Plate conflict without confirmation.
- `404_CUSTOMER_NOT_FOUND`: Invalid customer.
- `403_FORBIDDEN`: Unauthorized actor.

### Endpoint: Get Customer or Vehicle Job History
- HTTP Method: `GET`
- URL: `/api/v1/history`
- Description: Return historical jobs by `customer_id` or `plate_number`.

#### Request Schema (JSON)
```json
{
  "customer_id": "integer, optional",
  "plate_number": "string, optional",
  "page": "integer, optional",
  "page_size": "integer, optional"
}
```

#### Response Schema (JSON)
```json
{
  "items": [
    {
      "job_id": 1001,
      "job_code": "JOB-20260506-0001",
      "state": "Closed",
      "created_at": "2026-05-01T08:00:00Z",
      "closed_at": "2026-05-02T15:00:00Z"
    }
  ],
  "page": 1,
  "page_size": 20,
  "total": 1
}
```

#### Validation Rules
- At least one of `customer_id` or `plate_number` is required.
- `page_size` max 100.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `400_VALIDATION_ERROR`: Missing query anchor.
- `404_NOT_FOUND`: No matching customer/vehicle.
- `403_FORBIDDEN`: Access denied by role scope.

## Module: Estimation & Approval

### Endpoint: Create Estimate Revision
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/estimates`
- Description: Create monotonic estimate revision with labor and material lines.

#### Request Schema (JSON)
```json
{
  "lines": [
    {
      "line_type": "string, required, enum: LABOR|MATERIAL",
      "description": "string, required",
      "quantity": "number, required",
      "unit_cost": "number, required"
    }
  ],
  "is_variable_scope": "boolean, optional",
  "created_by": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "estimate_id": 3007,
  "job_id": 1001,
  "revision_no": 4,
  "labor_total": 2500000,
  "material_total": 1800000,
  "grand_total": 4300000,
  "status": "Submitted"
}
```

#### Validation Rules
- At least one estimate line is required.
- `quantity` and `unit_cost` must be non-negative.
- `revision_no` is server-generated and strictly increasing.

#### State Transition Rules (if applicable)
- If job state is `Created`, successful revision sets state to `Estimated`.
- New revision after approval supersedes prior approval and forces re-approval gate.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid estimate payload.
- `409_REVISION_CONFLICT`: Monotonic revision constraint violated.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `403_FORBIDDEN`: Actor lacks estimate permission.

### Endpoint: Approve Estimate Revision
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/estimates/{estimate_id}/approvals`
- Description: Capture customer decision bound to exactly one latest estimate revision.

#### Request Schema (JSON)
```json
{
  "approval_status": "string, required, enum: Approved|Rejected",
  "channel": "string, required, enum: InPerson|Phone|Message|Other",
  "note": "string, optional",
  "customer_id": "integer, required",
  "approved_by_user_id": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "estimate_id": 3007,
  "revision_no": 4,
  "approval_status": "Approved",
  "is_latest_revision": true,
  "job_state": "Approved",
  "approved_at": "2026-05-06T11:45:00Z"
}
```

#### Validation Rules
- Approval must target latest revision only.
- `approval_status`, `channel`, `customer_id`, `approved_by_user_id`, `expected_version`, `request_id` are required.

#### State Transition Rules (if applicable)
- `Approved` decision moves job to `Approved`.
- `Rejected` decision requires route to `On Hold` or `Cancelled`.

#### Error Cases
- `409_STALE_APPROVAL`: Target revision is not latest.
- `422_INVALID_CUSTOMER_BINDING`: Customer does not match job.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `403_FORBIDDEN`: Unauthorized approval actor.

### Endpoint: Submit Change Request and Approval Action
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/change-requests`
- Description: Register scope/cost delta and enforce significant-cost approval gate.

#### Request Schema (JSON)
```json
{
  "based_on_estimate_id": "integer, required",
  "revised_estimate_id": "integer, required",
  "reason": "string, required",
  "scope_delta": "string, required",
  "safety_critical": "boolean, optional",
  "emergency_override": {
    "enabled": "boolean, optional",
    "manager_id": "integer, required if enabled",
    "override_reason": "string, required if enabled"
  },
  "actor_id": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "change_request_id": 440,
  "cost_delta": 1200000,
  "cost_delta_pct": 0.1379,
  "significant_change_flag": true,
  "requires_customer_approval": true,
  "status": "PendingApproval",
  "non_safety_expansion_blocked": true
}
```

#### Validation Rules
- `cost_delta = revised_estimate_total - latest_approved_estimate_total`.
- Significant when `cost_delta > 0` and (`cost_delta >= absolute_threshold` OR `cost_delta_pct >= percent_threshold`).
- Emergency override requires manager reason and 24h post-facto confirmation deadline.

#### State Transition Rules (if applicable)
- No direct state transition.
- Significant unapproved change blocks non-safety billable expansion.

#### Error Cases
- `422_MISSING_APPROVAL_FOR_SIGNIFICANT_CHANGE`: Required approval not present.
- `403_OVERRIDE_NOT_ALLOWED`: Emergency override actor unauthorized.
- `409_CHANGE_REQUEST_CONFLICT`: Duplicate active change request.
- `400_VALIDATION_ERROR`: Missing reason/scope fields.

## Module: Execution & Worklog

### Endpoint: Start Execution
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/execution/start`
- Description: Start execution after approval and assignment preconditions pass.

#### Request Schema (JSON)
```json
{
  "actor_id": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "state": "In Progress",
  "started_at": "2026-05-06T12:00:00Z",
  "optimistic_lock_version": 8
}
```

#### Validation Rules
- Job must have latest approved estimate.
- Job must have one active primary worker.
- `expected_version` must match current version.

#### State Transition Rules (if applicable)
- Allowed only `Approved -> In Progress` and `On Hold -> In Progress` with valid approval.

#### Error Cases
- `422_PRECONDITION_FAILED`: Missing assignment or approval.
- `409_INVALID_TRANSITION`: Start from invalid state.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `403_FORBIDDEN`: Unauthorized actor.

### Endpoint: Create Work Log Entry
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/worklogs`
- Description: Record worker labor activity for timeline and final costing.

#### Request Schema (JSON)
```json
{
  "worker_user_id": "integer, required",
  "description": "string, required",
  "labor_hours": "number, required",
  "labor_rate": "number, required",
  "logged_at": "datetime, optional",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "worklog_id": 8801,
  "job_id": 1001,
  "worker_user_id": 31,
  "labor_cost": 450000,
  "is_finalized": false,
  "logged_at": "2026-05-06T12:10:00Z"
}
```

#### Validation Rules
- `labor_hours >= 0`, `labor_rate >= 0`.
- Worker must be active primary or supporting assignee on job.
- Job state must be `In Progress` or `Rework`.

#### State Transition Rules (if applicable)
- No direct state transition.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid labor values.
- `403_ASSIGNMENT_REQUIRED`: Worker not assigned to job.
- `409_STATE_BLOCKED`: Job not in executable state.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.

### Endpoint: Finalize Work Log Entry
- HTTP Method: `POST`
- URL: `/api/v1/worklogs/{worklog_id}/finalize`
- Description: Lock worklog entry from further mutation.

#### Request Schema (JSON)
```json
{
  "actor_id": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "worklog_id": 8801,
  "is_finalized": true,
  "finalized_at": "2026-05-06T12:15:00Z"
}
```

#### Validation Rules
- Only entry owner, active primary worker, or manager can finalize.
- Finalized entries are immutable.

#### State Transition Rules (if applicable)
- No state change.

#### Error Cases
- `403_FORBIDDEN`: Actor lacks finalize permission.
- `409_ALREADY_FINALIZED`: Entry already locked.
- `404_WORKLOG_NOT_FOUND`: Invalid worklog ID.

## Module: Material Management

### Endpoint: Record Material Purchase
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/materials/purchases`
- Description: Record purchased material ledger event.

#### Request Schema (JSON)
```json
{
  "material_id": "integer, required",
  "quantity_purchased": "number, required",
  "unit_cost": "number, required",
  "purchased_at": "datetime, optional",
  "recorded_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "purchase_event_id": 7001,
  "job_id": 1001,
  "material_id": 90,
  "total_cost": 600000,
  "recorded_at": "2026-05-06T12:20:00Z"
}
```

#### Validation Rules
- `quantity_purchased >= 0`, `unit_cost >= 0`.
- Purchase and consumption must remain separate ledgers.

#### State Transition Rules (if applicable)
- No state transition.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid purchase quantity/cost.
- `404_MATERIAL_OR_JOB_NOT_FOUND`: Invalid reference.
- `403_FORBIDDEN`: Unauthorized actor.

### Endpoint: Record Material Consumption
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/materials/consumptions`
- Description: Record consumed material used for billable invoice totals.

#### Request Schema (JSON)
```json
{
  "material_id": "integer, required",
  "quantity_consumed": "number, required",
  "unit_cost_snapshot": "number, required",
  "billable_flag": "boolean, optional",
  "note": "string, optional",
  "consumed_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "consumption_event_id": 7102,
  "job_id": 1001,
  "material_id": 90,
  "total_cost": 240000,
  "billable_flag": true
}
```

#### Validation Rules
- `quantity_consumed >= 0`, `unit_cost_snapshot >= 0`.
- Only consumed-material totals are invoice billable by default.

#### State Transition Rules (if applicable)
- No direct transition.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid consumption payload.
- `409_STATE_BLOCKED`: Job not executable (`In Progress`/`Rework`).
- `403_FORBIDDEN`: Actor not assigned/authorized.

### Endpoint: Resolve Material Discrepancy
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/materials/discrepancies/resolve`
- Description: Resolve consumed-vs-purchased mismatch by adjustment or manager override.

#### Request Schema (JSON)
```json
{
  "resolution_type": "string, required, enum: PURCHASE_ADJUSTMENT|MANAGER_OVERRIDE",
  "quantity_delta": "number, optional",
  "amount_delta": "number, optional",
  "override_reason": "string, required if MANAGER_OVERRIDE",
  "approved_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "job_id": 1001,
  "discrepancy_open": false,
  "resolved_by": 9,
  "resolution_type": "PURCHASE_ADJUSTMENT",
  "resolved_at": "2026-05-06T12:30:00Z"
}
```

#### Validation Rules
- Closure is blocked while unresolved discrepancy exists.
- Manager override requires role authorization and reason.

#### State Transition Rules (if applicable)
- No direct transition.
- Transition to `Closed` remains blocked until discrepancy resolved.

#### Error Cases
- `422_DISCREPANCY_NOT_RESOLVED`: Invalid or insufficient resolution.
- `403_FORBIDDEN`: Override attempted by unauthorized role.
- `400_VALIDATION_ERROR`: Missing mandatory resolution fields.

## Module: Quality Control & Rework

### Endpoint: Submit Internal QC Result
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/qc/internal`
- Description: Record internal QC and route workflow to customer acceptance or rework.

#### Request Schema (JSON)
```json
{
  "result": "string, required, enum: Pass|Fail",
  "reason_code": "string, required if Fail",
  "note": "string, optional",
  "checked_by": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "qc_check_id": 1202,
  "job_id": 1001,
  "result": "Pass",
  "next_state": "Pending Customer Acceptance",
  "checked_at": "2026-05-06T12:40:00Z"
}
```

#### Validation Rules
- `result`, `checked_by`, `expected_version`, `request_id` are required.
- `reason_code` required on `Fail`.

#### State Transition Rules (if applicable)
- `Pending Internal QC -> Pending Customer Acceptance` on pass.
- `Pending Internal QC -> Rework` on fail.

#### Error Cases
- `409_INVALID_TRANSITION`: QC submitted outside pending QC state.
- `412_VERSION_CONFLICT`: Optimistic lock mismatch.
- `400_VALIDATION_ERROR`: Missing fail reason.
- `403_FORBIDDEN`: Unauthorized checker role.

### Endpoint: Submit Customer Acceptance Result
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/acceptance`
- Description: Capture customer acceptance or rejection after internal QC pass.

#### Request Schema (JSON)
```json
{
  "result": "string, required, enum: Accepted|Rejected",
  "reason_code": "string, required if Rejected",
  "note": "string, optional",
  "captured_by": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "acceptance_id": 2205,
  "job_id": 1001,
  "result": "Accepted",
  "next_state": "Completed",
  "captured_at": "2026-05-06T12:50:00Z"
}
```

#### Validation Rules
- Acceptance only valid after internal QC pass.
- Rejection requires explicit reason.

#### State Transition Rules (if applicable)
- `Pending Customer Acceptance -> Completed` on acceptance.
- `Pending Customer Acceptance -> Rework` on rejection.

#### Error Cases
- `409_INVALID_TRANSITION`: Acceptance attempted in wrong state.
- `412_VERSION_CONFLICT`: Version mismatch.
- `400_VALIDATION_ERROR`: Missing rejection reason.
- `403_FORBIDDEN`: Unauthorized capture actor.

### Endpoint: Create Rework Cycle
- HTTP Method: `POST`
- URL: `/api/v1/jobs/{job_id}/rework-cycles`
- Description: Register a categorized rework iteration with escalation checks.

#### Request Schema (JSON)
```json
{
  "category": "string, required, enum: Free Warranty Rework|Paid Scope Expansion|Goodwill Rework",
  "reason": "string, required",
  "owner_user_id": "integer, required",
  "additional_labor_cost": "number, optional",
  "additional_material_cost": "number, optional",
  "manager_approval_note": "string, required if Goodwill Rework",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "rework_cycle_id": 310,
  "job_id": 1001,
  "cycle_no": 3,
  "category": "Goodwill Rework",
  "escalation_level": "MandatoryReview",
  "created_at": "2026-05-06T12:55:00Z"
}
```

#### Validation Rules
- Category must be one of the defined enum values.
- Goodwill requires manager-authorized reason.
- Escalation alert at cycle `>= 2`; mandatory review at cycle `>= 3` or cumulative rework cost `> 20%` approved estimate.

#### State Transition Rules (if applicable)
- Rework cycle creation keeps/sets job in `Rework`.
- Return path from rework is `Rework -> Pending Internal QC`.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid category or missing reason.
- `403_FORBIDDEN`: Unauthorized goodwill authorization.
- `409_REWORK_CONCURRENCY_CONFLICT`: Duplicate cycle number due to race.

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

## Module: Queue & Operations

### Endpoint: Get Priority Queue
- HTTP Method: `GET`
- URL: `/api/v1/operations/queue`
- Description: Return deterministic waiting queue ordering under configured rules.

#### Request Schema (JSON)
```json
{
  "state_filter": "string[], optional",
  "page": "integer, optional",
  "page_size": "integer, optional"
}
```

#### Response Schema (JSON)
```json
{
  "items": [
    {
      "job_id": 1009,
      "priority": "Emergency",
      "approval_timestamp": "2026-05-06T10:01:00Z",
      "created_at": "2026-05-06T09:00:00Z",
      "queue_rank": 1
    }
  ],
  "high_load_mode": true
}
```

#### Validation Rules
- Queue order sort keys: priority desc (`Emergency` first), then approval time asc, then creation time asc.
- `page_size` max 100.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid pagination/filter.
- `403_FORBIDDEN`: Unauthorized queue access.

### Endpoint: Execute Emergency Preemption
- HTTP Method: `POST`
- URL: `/api/v1/operations/queue/preemptions`
- Description: Preempt non-started `Normal/Low` jobs for emergency jobs in high-load conditions.

#### Request Schema (JSON)
```json
{
  "emergency_job_id": "integer, required",
  "preempted_job_ids": "integer[], required",
  "reason": "string, required",
  "actor_id": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "preemption_id": "string",
  "emergency_job_id": 1009,
  "preempted_job_ids": [1010, 1012],
  "recorded_at": "2026-05-06T13:20:00Z"
}
```

#### Validation Rules
- `emergency_job_id`, `preempted_job_ids`, `reason`, `actor_id`, `request_id` are required.
- Preempted jobs must be non-started and priority `Normal` or `Low`.

#### State Transition Rules (if applicable)
- Preempted jobs remain in queue states; no forced lifecycle mutation unless explicitly transitioned.

#### Error Cases
- `422_INVALID_PREEMPT_TARGET`: Target job already started or disallowed priority.
- `403_FORBIDDEN`: Actor lacks manager preemption permission.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.

### Endpoint: Update Operations Config
- HTTP Method: `PATCH`
- URL: `/api/v1/operations/config`
- Description: Update high-load capacity and queue policy thresholds.

#### Request Schema (JSON)
```json
{
  "high_load_capacity": "integer, optional",
  "rework_alert_threshold": "integer, optional",
  "rework_mandatory_review_threshold": "integer, optional",
  "actor_id": "integer, required",
  "expected_config_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "config_version": 15,
  "high_load_capacity": 12,
  "rework_alert_threshold": 2,
  "rework_mandatory_review_threshold": 3,
  "updated_at": "2026-05-06T13:25:00Z"
}
```

#### Validation Rules
- Only owner/manager can update operational policy settings.
- Values must be positive and logically consistent.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `403_FORBIDDEN`: Unauthorized config update.
- `412_CONFIG_VERSION_CONFLICT`: Concurrent setting update conflict.
- `400_VALIDATION_ERROR`: Invalid threshold values.

## Module: Audit & System

### Endpoint: Login
- HTTP Method: `POST`
- URL: `/api/v1/auth/login`
- Description: Authenticate user and issue access/refresh tokens.

#### Request Schema (JSON)
```json
{
  "username": "string, required",
  "password": "string, required",
  "device_id": "string, optional",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "user_id": 9,
  "access_token": "string",
  "access_token_expires_at": "2026-05-06T14:05:00Z",
  "refresh_token": "string",
  "refresh_token_expires_at": "2026-06-05T14:00:00Z",
  "roles": ["OWNER_MANAGER"]
}
```

#### Validation Rules
- `username`, `password`, `request_id` are required.
- Account lock policy applies after configured failed-attempt threshold.
- Failed login response must not reveal whether username exists.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `401_INVALID_CREDENTIALS`: Username/password mismatch.
- `423_ACCOUNT_LOCKED`: Lockout policy active.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.

### Endpoint: Refresh Token
- HTTP Method: `POST`
- URL: `/api/v1/auth/refresh`
- Description: Rotate refresh token and issue new access token pair.

#### Request Schema (JSON)
```json
{
  "refresh_token": "string, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "access_token": "string",
  "access_token_expires_at": "2026-05-06T14:20:00Z",
  "refresh_token": "string",
  "refresh_token_expires_at": "2026-06-05T14:15:00Z",
  "token_type": "Bearer"
}
```

#### Validation Rules
- Refresh token must be active, unrevoked, and unexpired.
- Token rotation invalidates prior refresh token lineage.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `401_INVALID_REFRESH_TOKEN`: Token malformed, revoked, or unknown.
- `401_REFRESH_TOKEN_EXPIRED`: Token expired.
- `409_DUPLICATE_REQUEST`: Idempotency conflict.

### Endpoint: Logout
- HTTP Method: `POST`
- URL: `/api/v1/auth/logout`
- Description: Revoke active session/refresh token.

#### Request Schema (JSON)
```json
{
  "refresh_token": "string, required",
  "actor_id": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "logged_out": true,
  "revoked_at": "2026-05-06T14:25:00Z"
}
```

#### Validation Rules
- `refresh_token`, `actor_id`, `request_id` are required.
- Logout is idempotent for already-revoked token.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `401_INVALID_REFRESH_TOKEN`: Token not valid for revocation.
- `403_FORBIDDEN`: Actor token mismatch or unauthorized revoke scope.
- `409_DUPLICATE_REQUEST`: Request conflict.

### Endpoint: Query Audit Logs
- HTTP Method: `GET`
- URL: `/api/v1/audit/logs`
- Description: Retrieve append-only audit events for investigation and compliance.

#### Request Schema (JSON)
```json
{
  "entity_type": "string, optional",
  "entity_id": "integer, optional",
  "actor_id": "integer, optional",
  "action_type": "string, optional",
  "action_status": "string, optional, enum: SUCCESS|BLOCKED|FAILED",
  "from_time": "datetime, optional",
  "to_time": "datetime, optional",
  "page": "integer, optional",
  "page_size": "integer, optional"
}
```

#### Response Schema (JSON)
```json
{
  "items": [
    {
      "audit_id": 50111,
      "occurred_at": "2026-05-06T13:30:00Z",
      "actor_id": 9,
      "entity_type": "Job",
      "entity_id": 1001,
      "action_type": "STATE_TRANSITION",
      "action_status": "SUCCESS",
      "request_id": "req-9f2d"
    }
  ],
  "page": 1,
  "page_size": 50,
  "total": 1
}
```

#### Validation Rules
- Time window max 31 days per query.
- `page_size` max 200.
- Viewer role must have audit read permission.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `400_VALIDATION_ERROR`: Invalid filter window.
- `403_FORBIDDEN`: Unauthorized audit access.

### Endpoint: Update System Settings
- HTTP Method: `PATCH`
- URL: `/api/v1/system/settings`
- Description: Update controlled business-policy settings with full audit trail.

#### Request Schema (JSON)
```json
{
  "settings": [
    {
      "setting_key": "string, required",
      "setting_value": "string, required"
    }
  ],
  "actor_id": "integer, required",
  "expected_version": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "applied_settings": [
    {
      "setting_key": "significant_cost_absolute_vnd",
      "old_value": "1000000",
      "new_value": "1500000"
    }
  ],
  "settings_version": 22,
  "updated_at": "2026-05-06T13:35:00Z"
}
```

#### Validation Rules
- Only owner/manager role can update settings.
- Supported keys are allowlisted.
- `expected_version` is mandatory for concurrency-safe config updates.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `403_FORBIDDEN`: Unauthorized actor.
- `412_VERSION_CONFLICT`: Setting version mismatch.
- `400_VALIDATION_ERROR`: Unknown key or invalid value.

### Endpoint: Assign User Role
- HTTP Method: `POST`
- URL: `/api/v1/system/roles/assignments`
- Description: Grant role to user for RBAC enforcement.

#### Request Schema (JSON)
```json
{
  "user_id": "integer, required",
  "role_code": "string, required",
  "assigned_by": "integer, required",
  "request_id": "string, required"
}
```

#### Response Schema (JSON)
```json
{
  "user_id": 31,
  "role_code": "TECHNICIAN",
  "assigned_at": "2026-05-06T13:40:00Z",
  "assignment_created": true
}
```

#### Validation Rules
- Role and user must exist.
- Duplicate grants are idempotent when payload matches.

#### State Transition Rules (if applicable)
- Not applicable.

#### Error Cases
- `404_USER_OR_ROLE_NOT_FOUND`: Invalid principal/role.
- `403_FORBIDDEN`: Missing RBAC-admin permission.
- `409_DUPLICATE_REQUEST`: Reused request id conflict.
