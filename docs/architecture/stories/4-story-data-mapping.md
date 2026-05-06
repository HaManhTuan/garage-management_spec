# BMAD Traceability Mapping - Epic 4 (Stories -> Database)

## Story 4.1: Internal QC checkpoint

### Tables Involved
- `qc_checks`, `jobs`, `job_state_history`, `audit_logs`

### Required Columns
- `qc_checks.job_id`, `qc_checks.result`, `qc_checks.reason_code`, `qc_checks.checked_by`, `qc_checks.checked_at`

### Constraints and Indexes
- Enum `qc_result`
- FK to job and checker

### Locking and Concurrency Strategy
- Lock job row when posting QC result and transition.

---

## Story 4.2: Customer acceptance checkpoint

### Tables Involved
- `customer_acceptances`, `jobs`, `job_state_history`, `audit_logs`

### Required Columns
- `customer_acceptances.job_id`, `customer_acceptances.result`, `customer_acceptances.reason_code`, `customer_acceptances.captured_by`, `customer_acceptances.captured_at`

### Constraints and Indexes
- Enum `acceptance_result`
- Transition validation via `jobs_validate_transition`

### Locking and Concurrency Strategy
- Acceptance write + transition executed under locked `jobs` row.

---

## Story 4.3: Rework categorization and costing

### Tables Involved
- `rework_cycles`, `jobs`, `work_logs`, `material_consumption_events`, `audit_logs`

### Required Columns
- `rework_cycles.job_id`, `rework_cycles.cycle_no`, `rework_cycles.category`, `rework_cycles.reason`, `rework_cycles.owner_user_id`, `rework_cycles.additional_labor_cost`, `rework_cycles.additional_material_cost`

### Constraints and Indexes
- UNIQUE (`job_id`, `cycle_no`)
- Enum `rework_category`

### Locking and Concurrency Strategy
- Allocate `cycle_no` under job lock to avoid duplicate cycles.

---

## Story 4.4: Rework escalation automation

### Tables Involved
- `rework_cycles`, `rework_escalations`, `system_settings`, `audit_logs`

### Required Columns
- `rework_escalations.job_id`, `rework_escalations.rework_cycle_id`, `rework_escalations.escalation_level`, `rework_escalations.triggered_reason`, `rework_escalations.reviewed_by`

### Constraints and Indexes
- Enum `escalation_level`
- FK `rework_cycle_id -> rework_cycles.id`

### Locking and Concurrency Strategy
- Escalation evaluator locks job rework scope and applies idempotent insert logic.

---

## Story 4.5: Acceptance delay reminders and escalation

### Tables Involved
- `jobs`, `job_state_history`, `system_settings`, `queue_events`, `audit_logs`

### Required Columns
- `jobs.current_state_code`, `jobs.updated_at`
- Reminder thresholds in `system_settings`
- `queue_events.event_type`, `queue_events.reason`, `queue_events.actor_id`, `queue_events.created_at`

### Constraints and Indexes
- `queue_events.event_type` enum includes scheduler-visible operational events
- `idx_queue_event_job`

### Locking and Concurrency Strategy
- Scheduler uses deterministic paging and row-level locking by job id.
- Reminder generation is idempotent by job + reminder window key in request correlation.
