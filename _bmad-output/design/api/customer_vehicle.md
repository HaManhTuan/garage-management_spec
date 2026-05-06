# API Specification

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
