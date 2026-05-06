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
