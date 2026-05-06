# BMAD Traceability Mapping - Epic 6 (Stories -> Database)

## Story 6.1: Priority queue ordering service

### Tables Involved
- `jobs`, `estimate_approvals`, `job_state_history`, `queue_events`, `audit_logs`

### Required Columns
- `jobs.priority`, `jobs.current_state_code`, `jobs.created_at`
- ordering timestamp from latest approval (`estimate_approvals.approved_at`) or canonical approved transition (`job_state_history.changed_at`)

### Constraints and Indexes
- `idx_jobs_priority`, `idx_jobs_state`, `idx_state_history_job`, `idx_queue_event_job`

### Locking and Concurrency Strategy
- Dispatcher claim uses `FOR UPDATE SKIP LOCKED` on queue candidates.

---

## Story 6.2: High-load mode and emergency preemption

### Tables Involved
- `jobs`, `queue_events`, `system_settings`, `audit_logs`

### Required Columns
- `system_settings` capacity threshold keys
- `queue_events.event_type`, `queue_events.impacted_job_id`, `queue_events.reason`

### Constraints and Indexes
- Queue event enum includes `Preempted`, `RescheduleSuggested`, `HighLoadEntered`, `HighLoadExited`
- `idx_queue_event_job`

### Locking and Concurrency Strategy
- Single coordinator lock for mode flip decisions.
- Preemption updates and event logs committed atomically.

---

## Story 6.3: Core operations dashboard metrics

### Tables Involved
- `jobs`, `job_state_history`, `work_logs`, `rework_cycles`, `queue_events`, `audit_logs`

### Required Columns
- State and transition timestamps
- Rework and queue event signals

### Constraints and Indexes
- `idx_jobs_state`, `idx_state_history_job`, `idx_worklog_job`, `idx_queue_event_job`

### Locking and Concurrency Strategy
- Run heavy reads on consistent snapshot (`REPEATABLE READ`) with report watermark.

---

## Story 6.4: Financial reporting outputs

### Tables Involved
- `payment_transactions`, `invoices`, `debts`, `debt_events`, `job_settlements`, `customer_credits`, `audit_logs`

### Required Columns
- Payment amount/time and adjustment flags
- Debt outstanding and aging fields
- Settlement snapshot values

### Constraints and Indexes
- Immutable payment triggers
- Debt formula trigger
- `idx_payment_job`, `idx_debt_state_due`, `idx_debt_event_debt`

### Locking and Concurrency Strategy
- Reporting uses snapshot timestamp and explicit inclusion policy (`paid_at` vs `entered_at`).

---

## Story 6.5: Cross-cutting audit observability

### Tables Involved
- `audit_logs` (cross-epic sink)

### Required Columns
- `audit_logs.occurred_at`, `audit_logs.actor_id`, `audit_logs.entity_type`, `audit_logs.entity_id`, `audit_logs.action_type`, `audit_logs.action_status`, `audit_logs.before_data`, `audit_logs.after_data`, `audit_logs.reason`, `audit_logs.request_id`, `audit_logs.ip_address`

### Constraints and Indexes
- Enum `action_status`
- `idx_audit_entity`, `idx_audit_action`

### Locking and Concurrency Strategy
- Append-only writes in same transaction as domain mutation.

---

## Story 6.6: Configuration and policy management governance

### Tables Involved
- `system_settings`, `audit_logs`, `users`

### Required Columns
- `system_settings.setting_key`, `system_settings.setting_value`, `system_settings.updated_at`, `system_settings.updated_by`
- Audit before/after value snapshots

### Constraints and Indexes
- `system_settings.setting_key` UNIQUE
- Trigger `system_settings_set_updated_at`

### Locking and Concurrency Strategy
- Config update acquires row lock on target setting key.
- Concurrent updates resolved by optimistic compare-and-set policy in service.

---

## Story 6.7: Audit query and investigation readiness

### Tables Involved
- `audit_logs`, `jobs`, `users`

### Required Columns
- Query filters: `entity_type`, `entity_id`, `action_type`, `actor_id`, `occurred_at`, `action_status`, `request_id`

### Constraints and Indexes
- Existing indexes: `idx_audit_entity`, `idx_audit_action`
- Required additional index for production filtering: (`actor_id`, `occurred_at`) on `audit_logs`
- Required optional partition strategy: monthly partition by `occurred_at` when row volume exceeds operational threshold

### Locking and Concurrency Strategy
- Read path is lock-free; use bounded time windows and index-only scans where possible.
