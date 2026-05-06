# API Specification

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
