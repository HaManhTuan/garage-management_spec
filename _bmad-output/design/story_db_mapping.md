<!-- markdownlint-disable MD022 MD024 MD032 MD012 -->

# BMAD Traceability Mapping - Consolidated Stories -> Database

## Story 1.0: Authentication foundation

### Tables Involved
- `users`, `user_roles`, `sessions`, `refresh_tokens`, `login_attempts`, `audit_logs`

### Required Columns
- `users.id`, `users.username`, `users.is_active`
- `user_roles.user_id`, `user_roles.role_id`
- `sessions.user_id`, `sessions.device_id`, `sessions.ip_address`, `sessions.user_agent`, `sessions.created_at`, `sessions.last_seen_at`, `sessions.revoked_at`
- `refresh_tokens.session_id`, `refresh_tokens.user_id`, `refresh_tokens.token_hash`, `refresh_tokens.issued_at`, `refresh_tokens.expires_at`, `refresh_tokens.revoked_at`, `refresh_tokens.replaced_by_token_id`
- `login_attempts.username`, `login_attempts.user_id`, `login_attempts.ip_address`, `login_attempts.attempted_at`, `login_attempts.success_flag`, `login_attempts.failure_reason`
- `audit_logs.actor_id`, `audit_logs.action_type`, `audit_logs.action_status`, `audit_logs.request_id`, `audit_logs.occurred_at`

### Constraints and Indexes
- `users.username` UNIQUE
- `sessions` FK `user_id -> users.id`
- `refresh_tokens` FK `session_id -> sessions.id`, FK `user_id -> users.id`, UNIQUE (`token_hash`)
- Partial UNIQUE index for one active refresh token chain head per session (`revoked_at IS NULL`)
- `login_attempts` index on (`username`, `attempted_at`) and (`ip_address`, `attempted_at`)
- `audit_logs` indexes `idx_audit_entity`, `idx_audit_action`

### Locking and Concurrency Strategy
- Login flow reads `users` with row lock when applying lockout counters and creating `sessions` + `refresh_tokens`.
- Refresh flow rotates token in one transaction: revoke old token, insert new token, set `replaced_by_token_id`, append `audit_logs`.
- Logout flow is idempotent; token/session revocation uses conditional update (`revoked_at IS NULL`) to avoid double-write races.
- Failed-attempt lockout uses atomic increment/update on lockout state to prevent concurrent bypass under brute-force attempts.

---

## Story 1.1: Role and permission baseline

### Tables Involved
- `roles`, `users`, `user_roles`, `audit_logs`

### Required Columns
- `roles.code`, `roles.name`
- `users.username`, `users.is_active`
- `user_roles.user_id`, `user_roles.role_id`, `user_roles.assigned_by`
- `audit_logs.actor_id`, `audit_logs.action_type`, `audit_logs.action_status`, `audit_logs.request_id`

### Constraints and Indexes
- `roles.code` UNIQUE
- `user_roles` PK (`user_id`, `role_id`)
- `idx_audit_entity`, `idx_audit_action`

### Locking and Concurrency Strategy
- Role grant/revoke transaction uses row locks on target `users` and `user_roles`.
- Duplicate grant protection by composite PK; retry on conflict.

---

## Story 1.2: Customer and vehicle master data

### Tables Involved
- `customers`, `vehicles`, `vehicle_customer_history`, `jobs`, `audit_logs`

### Required Columns
- `customers.code`, `customers.name`, `customers.phone`
- `vehicles.plate_number`, `vehicles.vehicle_type`
- `vehicle_customer_history.vehicle_id`, `vehicle_customer_history.customer_id`, `vehicle_customer_history.confirmed_by`

### Constraints and Indexes
- `customers.code` UNIQUE
- `vehicles.plate_number` UNIQUE
- `idx_vehicle_history_vehicle`, `idx_vehicle_history_customer`
- CHECK on `vehicle_customer_history` date range

### Locking and Concurrency Strategy
- Vehicle intake uses upsert on `vehicles.plate_number`.
- Confirmation write path locks active history rows for same vehicle.

---

## Story 1.3: Job creation and unique identity

### Tables Involved
- `jobs`, `job_states`, `job_state_history`, `audit_logs`

### Required Columns
- `jobs.job_code`, `jobs.customer_id`, `jobs.vehicle_id`, `jobs.complaint`, `jobs.current_state_code`, `jobs.optimistic_lock_version`
- `job_state_history.job_id`, `job_state_history.from_state_code`, `job_state_history.to_state_code`, `job_state_history.request_id`

### Constraints and Indexes
- `jobs.job_code` UNIQUE
- FK `jobs.current_state_code -> job_states.code`
- `idx_state_history_job`

### Locking and Concurrency Strategy
- Generate `job_code` with uniqueness retry.
- Persist job + initial state history + audit in one transaction.

---

## Story 1.4: State machine enforcement service

### Tables Involved
- `jobs`, `job_state_transition_rules`, `job_state_history`, `job_worker_assignments`, `estimates`, `audit_logs`

### Required Columns
- `jobs.current_state_code`, `jobs.latest_approved_estimate_id`, `jobs.optimistic_lock_version`
- `job_state_transition_rules.from_state_code`, `job_state_transition_rules.to_state_code`, `job_state_transition_rules.requires_reason`
- `job_worker_assignments.role_on_job`, `job_worker_assignments.effective_to`

### Constraints and Indexes
- UNIQUE (`from_state_code`, `to_state_code`) on transition rules
- Trigger `jobs_validate_transition`
- Trigger `jobs_validate_latest_approved_estimate`
- `uq_active_primary_worker_per_job`

### Locking and Concurrency Strategy
- Transition command acquires lock on `jobs` row (`FOR UPDATE`).
- Update predicate includes `optimistic_lock_version`.
- Commit includes state update + history + audit atomically.

---

## Story 1.5: On-hold and closure immutability safeguards

### Tables Involved
- `jobs`, `estimates`, `estimate_approvals`, `job_state_history`, `job_settlements`, `audit_logs`

### Required Columns
- `jobs.current_state_code`, `jobs.latest_approved_estimate_id`
- `estimate_approvals.is_superseded`, `estimate_approvals.approval_status`
- `job_settlements.prepayment_disposition`, `job_settlements.approver_id`

### Constraints and Indexes
- Trigger `jobs_validate_transition` blocks transitions from `Closed`
- Trigger `estimate_approvals_validate_latest`
- `job_settlements.job_id` UNIQUE

### Locking and Concurrency Strategy
- Resume/close command locks `jobs` and related settlement row.
- Re-validate latest active approval inside transaction before transition.

---

## Story 1.6: Command idempotency and optimistic concurrency guard

### Tables Involved
- `jobs`, `job_state_history`, `payment_transactions`, `audit_logs`

### Required Columns
- `jobs.optimistic_lock_version`
- `job_state_history.request_id`
- `payment_transactions.request_id`
- `audit_logs.request_id`

### Constraints and Indexes
- UNIQUE partial index `uq_payment_transactions_request_id`
- Required request correlation in mutation API for replay-safe behavior

### Locking and Concurrency Strategy
- All mutation endpoints require idempotency key (`request_id`).
- First successful commit wins; conflicting version update is rejected and audited as `BLOCKED`.

---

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

---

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

---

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

---

## Story 5.1: Immutable payment ledger

### Tables Involved
- `payment_transactions`, `invoices`, `jobs`, `audit_logs`

### Required Columns
- `payment_transactions.job_id`, `payment_transactions.invoice_id`, `payment_transactions.payment_method`, `payment_transactions.amount`, `payment_transactions.paid_at`, `payment_transactions.entered_at`, `payment_transactions.entered_by`, `payment_transactions.is_adjustment`, `payment_transactions.reference_txn_id`, `payment_transactions.request_id`

### Constraints and Indexes
- `payment_transactions_no_update`, `payment_transactions_no_delete`
- CHECK adjustment/reference pairing
- CHECK `amount > 0`
- FK (`invoice_id`, `job_id`) -> `invoices`
- UNIQUE partial `request_id`
- `idx_payment_job`

### Locking and Concurrency Strategy
- Apply payment in transaction locking invoice/debt/job financial rows.

---

## Story 5.2: Debt record creation and status automation

### Tables Involved
- `debts`, `debt_events`, `payment_transactions`, `customer_credits`, `jobs`, `audit_logs`

### Required Columns
- `debts.principal_amount`, `debts.approved_credit_amount`, `debts.paid_amount`, `debts.outstanding_amount`, `debts.due_date`, `debts.state`, `debts.days_overdue`, `debts.aging_bucket`, `debts.last_evaluated_at`
- `debt_events.event_type`, `debt_events.previous_state`, `debt_events.new_state`, `debt_events.actor_id`

### Constraints and Indexes
- `debts.job_id` UNIQUE
- Trigger `debts_validate_formula`
- `idx_debt_state_due`
- `idx_debt_event_debt`

### Locking and Concurrency Strategy
- Lock debt row for recompute/update/event append.

---

## Story 5.3: Debt aging and scheduler

### Tables Involved
- `debts`, `debt_events`, `audit_logs`

### Required Columns
- `debts.state`, `debts.due_date`, `debts.outstanding_amount`, `debts.days_overdue`, `debts.aging_bucket`, `debts.last_evaluated_at`

### Constraints and Indexes
- `idx_debt_state_due`
- Enum `debt_aging_bucket`

### Locking and Concurrency Strategy
- Midnight scheduler and event-driven updater use row-level lock and deterministic ordering.

---

## Story 5.4: Write-off governance

### Tables Involved
- `debts`, `debt_events`, `audit_logs`

### Required Columns
- `debts.state`, `debts.written_off_amount`, `debts.writeoff_reason`, `debts.writeoff_approved_by`

### Constraints and Indexes
- CHECK requiring reason + approver for `Written Off`

### Locking and Concurrency Strategy
- Write-off command locks debt row and re-validates outstanding before commit.

---

## Story 5.5: Cancellation settlement and prepayment disposition

### Tables Involved
- `job_settlements`, `jobs`, `work_logs`, `material_consumption_events`, `payment_transactions`, `customer_credits`, `audit_logs`

### Required Columns
- `job_settlements.settlement_type`, `job_settlements.consumed_labor_cost`, `job_settlements.consumed_material_cost`, `job_settlements.payments_received`, `job_settlements.outstanding_amount`, `job_settlements.refund_amount`, `job_settlements.credit_amount`, `job_settlements.prepayment_disposition`, `job_settlements.approver_id`

### Constraints and Indexes
- `job_settlements.job_id` UNIQUE
- Non-negative financial CHECK constraints
- Enum `prepayment_disposition`

### Locking and Concurrency Strategy
- Final settlement computation locks payment/debt/settlement scope for target job.

---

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

