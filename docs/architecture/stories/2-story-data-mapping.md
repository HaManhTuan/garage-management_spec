# BMAD Traceability Mapping - Epic 2 (Stories -> Database)

## Story 2.1: Estimate revision model

### Tables Involved
- `estimates`, `estimate_lines`, `jobs`, `job_state_history`, `audit_logs`

### Required Columns
- `estimates.job_id`, `estimates.revision_no`, `estimates.status`, `estimates.grand_total`
- `estimate_lines.estimate_id`, `estimate_lines.line_type`, `estimate_lines.quantity`, `estimate_lines.unit_cost`, `estimate_lines.line_total`

### Constraints and Indexes
- UNIQUE (`job_id`, `revision_no`)
- Trigger `estimates_validate_revision`
- `idx_estimate_lines_estimate`

### Locking and Concurrency Strategy
- Lock target `jobs` row when allocating next revision.
- Compute totals server-side from lines within same transaction.

---

## Story 2.2: Customer estimate approval capture

### Tables Involved
- `estimate_approvals`, `estimates`, `jobs`, `job_state_history`, `audit_logs`

### Required Columns
- `estimate_approvals.estimate_id`, `estimate_approvals.job_id`, `estimate_approvals.customer_id`, `estimate_approvals.channel`, `estimate_approvals.approved_by_user_id`, `estimate_approvals.approved_at`, `estimate_approvals.is_superseded`
- `jobs.latest_approved_estimate_id`, `jobs.current_state_code`

### Constraints and Indexes
- FK (`estimate_id`, `job_id`) and FK (`job_id`, `customer_id`)
- `uq_active_approval_per_estimate`
- Trigger `estimate_approvals_validate_latest`

### Locking and Concurrency Strategy
- Lock `jobs` and latest `estimates` rows before approval write.
- Approval + job update + state history + audit in one transaction.

---

## Story 2.3: Stale approval prevention

### Tables Involved
- `estimates`, `estimate_approvals`, `audit_logs`

### Required Columns
- `estimates.job_id`, `estimates.revision_no`
- `estimate_approvals.estimate_id`, `estimate_approvals.job_id`

### Constraints and Indexes
- Trigger `estimate_approvals_validate_latest`
- `uq_active_approval_per_estimate`

### Locking and Concurrency Strategy
- Approval insert executes with latest-revision validation at commit time.
- Stale attempt is blocked and written to `audit_logs`.

---

## Story 2.4: Significant-cost change rule engine

### Tables Involved
- `change_requests`, `jobs`, `estimates`, `system_settings`, `audit_logs`

### Required Columns
- `change_requests.based_on_estimate_id`, `change_requests.revised_estimate_id`, `change_requests.cost_delta`, `change_requests.cost_delta_pct`, `change_requests.significant_change_flag`, `change_requests.requires_customer_approval`, `change_requests.status`
- `system_settings.setting_key`, `system_settings.setting_value`, `system_settings.updated_by`

### Constraints and Indexes
- FKs from `change_requests` to job-scoped estimates
- `idx_change_job`
- `system_settings.setting_key` UNIQUE

### Locking and Concurrency Strategy
- Lock `jobs` row and read settings in same snapshot transaction.
- Persist evaluated thresholds in audit payload for forensic repeatability.

---

## Story 2.5: Change approval gate and emergency override

### Tables Involved
- `change_requests`, `emergency_overrides`, `estimate_approvals`, `work_logs`, `material_consumption_events`, `audit_logs`

### Required Columns
- `emergency_overrides.job_id`, `emergency_overrides.change_request_id`, `emergency_overrides.safety_scope_tag`, `emergency_overrides.manager_id`, `emergency_overrides.confirmation_deadline`, `emergency_overrides.postfacto_customer_confirmed_at`

### Constraints and Indexes
- CHECK deadline <= override + 24h
- FKs to `jobs`, `change_requests`, `users`

### Locking and Concurrency Strategy
- Gate check locks current `change_requests` row.
- Non-safety expansion writes re-check gate condition before commit.
