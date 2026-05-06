# API Specification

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
