# API Specification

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
