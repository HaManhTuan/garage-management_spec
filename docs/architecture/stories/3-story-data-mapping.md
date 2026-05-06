# BMAD Traceability Mapping - Epic 3 (Stories -> Database)

## Story 3.1: Primary and supporting worker assignment

### Tables Involved
- `job_worker_assignments`, `jobs`, `users`, `audit_logs`

### Required Columns
- `job_worker_assignments.job_id`, `job_worker_assignments.user_id`, `job_worker_assignments.role_on_job`, `job_worker_assignments.effective_from`, `job_worker_assignments.effective_to`, `job_worker_assignments.changed_by`

### Constraints and Indexes
- `uq_active_primary_worker_per_job`
- `idx_assign_job`, `idx_assign_active`

### Locking and Concurrency Strategy
- Lock active assignment set for job before primary replacement.

---

## Story 3.2: Assignment history and reassignment audit

### Tables Involved
- `job_worker_assignments`, `audit_logs`

### Required Columns
- `effective_from`, `effective_to`, `change_reason`, `changed_by`

### Constraints and Indexes
- CHECK effective range validity
- `idx_assign_job`

### Locking and Concurrency Strategy
- Close-old + open-new assignment rows committed atomically.

---

## Story 3.3: Execution worklog events

### Tables Involved
- `work_logs`, `jobs`, `job_worker_assignments`, `audit_logs`

### Required Columns
- `work_logs.job_id`, `work_logs.worker_user_id`, `work_logs.description`, `work_logs.labor_hours`, `work_logs.labor_rate`, `work_logs.labor_cost`, `work_logs.logged_at`, `work_logs.is_finalized`

### Constraints and Indexes
- CHECK non-negative labor values
- `idx_worklog_job`

### Locking and Concurrency Strategy
- Validate assignment and job state inside transaction.
- Finalized logs treated as immutable in service command policy.

---

## Story 3.4: Purchased vs consumed material ledger

### Tables Involved
- `material_purchase_events`, `material_purchase_adjustments`, `material_consumption_events`, `materials`, `audit_logs`

### Required Columns
- Purchase: `quantity_purchased`, `unit_cost`, `total_cost`, `recorded_by`
- Consumption: `quantity_consumed`, `unit_cost_snapshot`, `total_cost`, `consumed_by`, `billable_flag`
- Adjustment: `adjustment_type`, `quantity_delta`, `amount_delta`, `approved_by`

### Constraints and Indexes
- `idx_purchase_job_material`
- `idx_consumption_job_material`
- CHECK non-negative quantity/cost at row level

### Locking and Concurrency Strategy
- Closure/invoice flow computes ledger rollup in locked job-financial transaction.

---

## Story 3.5: Material discrepancy controls

### Tables Involved
- `material_purchase_events`, `material_purchase_adjustments`, `material_consumption_events`, `job_settlements`, `audit_logs`

### Required Columns
- Aggregate by (`job_id`, `material_id`) across purchase, adjustment, consumption
- Manager override reason in settlement/audit evidence

### Constraints and Indexes
- Uses existing ledger indexes for aggregate scans
- No cross-table CHECK available for aggregate discrepancy formula

### Locking and Concurrency Strategy
- Pre-closure discrepancy check runs with lock on job financial scope.
- Block closure if `consumed > net_purchased` without authorized override.
