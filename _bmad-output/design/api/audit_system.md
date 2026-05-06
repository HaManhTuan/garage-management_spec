# API Specification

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
