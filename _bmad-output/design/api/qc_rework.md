# API Specification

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
