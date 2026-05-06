# BMAD Traceability Mapping - Epic 1 (Stories -> Database)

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
