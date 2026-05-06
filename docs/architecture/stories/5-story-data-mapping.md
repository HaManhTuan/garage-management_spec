# BMAD Traceability Mapping - Epic 5 (Stories -> Database)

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
