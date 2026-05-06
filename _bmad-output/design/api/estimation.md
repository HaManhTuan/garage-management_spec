# API Specification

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
