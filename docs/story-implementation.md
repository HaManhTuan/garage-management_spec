# Story -> Implementation Guide

## Epic 1: Foundation, Master Data, Job Lifecycle

### Story 1.0 Authentication foundation

- DB tables: `users`, `roles`, `user_roles`, `audit_logs`
- APIs: Login, Refresh Token, Logout
- Rules: token lifecycle, active user validation, audited auth actions

### Story 1.1 Role and permission baseline

- DB tables: `roles`, `users`, `user_roles`, `audit_logs`
- APIs: Assign User Role, Update System Settings (role policy scope)
- Rules: RBAC enforcement, grant/revoke auditability, no implicit role escalation

### Story 1.2 Customer and vehicle master data

- DB tables: `customers`, `vehicles`, `vehicle_customer_history`, `jobs`, `audit_logs`
- APIs: Create or Update Customer, Create or Update Vehicle and Customer Link Confirmation, Get Customer or Vehicle Job History
- Rules: unique customer code/plate, relationship confirmation, historical ownership continuity

### Story 1.3 Job creation and unique identity

- DB tables: `jobs`, `job_states`, `job_state_history`, `audit_logs`
- APIs: Create Job
- Rules: unique `job_code`, initial state creation, atomic state history + audit

### Story 1.4 State machine enforcement service

- DB tables: `jobs`, `job_state_transition_rules`, `job_state_history`, `job_worker_assignments`, `estimates`, `audit_logs`
- APIs: Transition Job State
- Rules: allowed edges only, `In Progress` prerequisites, terminal-state enforcement

### Story 1.5 On-hold and closure immutability safeguards

- DB tables: `jobs`, `estimate_approvals`, `job_state_history`, `job_settlements`, `audit_logs`
- APIs: Transition Job State, Finalize Settlement and Close Job
- Rules: hold reason requirement, closed immutability, closure preconditions

### Story 1.6 Command idempotency and optimistic concurrency guard

- DB tables: `jobs`, `job_state_history`, `payment_transactions`, `audit_logs`
- APIs: all mutation endpoints
- Rules: mandatory `request_id`, optimistic lock checks, replay-safe behavior

## Epic 2: Estimation, Approval, Change Governance

### Story 2.1 Estimate revision model

- DB tables: `estimates`, `estimate_lines`, `jobs`, `audit_logs`
- APIs: Create Estimate Revision
- Rules: monotonic `revision_no`, estimate totals integrity, job-scoped estimate linkage

### Story 2.2 Customer estimate approval capture

- DB tables: `estimate_approvals`, `estimates`, `jobs`, `customers`, `audit_logs`
- APIs: Approve Estimate Revision
- Rules: approval references exact revision, channel/actor/timestamp required

### Story 2.3 Stale approval prevention

- DB tables: `estimates`, `estimate_approvals`, `jobs`, `audit_logs`
- APIs: Approve Estimate Revision
- Rules: reject non-latest approval, supersede stale approvals, require re-approval

### Story 2.4 Significant-cost change rule engine

- DB tables: `change_requests`, `estimates`, `system_settings`, `audit_logs`
- APIs: Submit Change Request and Approval Action
- Rules: delta threshold checks, positive significant delta requires extra approval

### Story 2.5 Change approval gate and emergency override

- DB tables: `change_requests`, `emergency_overrides`, `estimates`, `jobs`, `audit_logs`
- APIs: Submit Change Request and Approval Action
- Rules: freeze non-approved billable expansion, emergency override with 24h confirmation deadline

## Epic 3: Execution, Ownership, Materials

### Story 3.1 Primary and supporting worker assignment

- DB tables: `job_worker_assignments`, `jobs`, `users`, `audit_logs`
- APIs: Upsert Worker Assignment
- Rules: exactly one active primary worker, supporting workers optional

### Story 3.2 Assignment history and reassignment audit

- DB tables: `job_worker_assignments`, `audit_logs`
- APIs: Upsert Worker Assignment
- Rules: no history overwrite, effective date ranges, reassignment reason traceability

### Story 3.3 Execution worklog events

- DB tables: `work_logs`, `jobs`, `job_worker_assignments`, `audit_logs`
- APIs: Start Execution, Create Work Log Entry, Finalize Work Log Entry
- Rules: worker accountability, finalized log protection, execution trace completeness

### Story 3.4 Purchased vs consumed material ledger

- DB tables: `materials`, `material_purchase_events`, `material_consumption_events`, `material_purchase_adjustments`, `audit_logs`
- APIs: Record Material Purchase, Record Material Consumption
- Rules: separate purchase vs consumption ledgers, invoice based on consumed only

### Story 3.5 Material discrepancy controls

- DB tables: `material_purchase_events`, `material_consumption_events`, `material_purchase_adjustments`, `jobs`, `audit_logs`
- APIs: Resolve Material Discrepancy
- Rules: block closure on unresolved discrepancy unless governed override policy applies

## Epic 4: QC, Acceptance, Rework

### Story 4.1 Internal QC checkpoint

- DB tables: `qc_checks`, `jobs`, `job_state_history`, `audit_logs`
- APIs: Submit Internal QC Result
- Rules: QC pass required before customer acceptance stage

### Story 4.2 Customer acceptance checkpoint

- DB tables: `customer_acceptances`, `jobs`, `job_state_history`, `audit_logs`
- APIs: Submit Customer Acceptance Result
- Rules: only accepted result allows completion; rejection routes to rework

### Story 4.3 Rework categorization and costing

- DB tables: `rework_cycles`, `jobs`, `work_logs`, `material_consumption_events`, `audit_logs`
- APIs: Create Rework Cycle
- Rules: required category (`Free Warranty Rework`, `Paid Scope Expansion`, `Goodwill Rework`), cost attribution

### Story 4.4 Rework escalation automation

- DB tables: `rework_cycles`, `rework_escalations`, `system_settings`, `audit_logs`
- APIs: Create Rework Cycle (with escalation side effects)
- Rules: alert and mandatory review thresholds

### Story 4.5 Acceptance delay reminders and escalation

- DB tables: `jobs`, `queue_events`, `system_settings`, `audit_logs`
- APIs: Get Priority Queue, Update Operations Config
- Rules: pending-acceptance aging tracking and escalation events

## Epic 5: Payments, Debt, Cancellation Settlement

### Story 5.1 Immutable payment ledger

- DB tables: `payment_transactions`, `invoices`, `jobs`, `audit_logs`
- APIs: Record Payment Transaction
- Rules: append-only entries, additive adjustments only, no update/delete

### Story 5.2 Debt record creation and status automation

- DB tables: `debts`, `debt_events`, `payment_transactions`, `customer_credits`, `audit_logs`
- APIs: Record Payment Transaction
- Rules: auto debt creation on partial payment, state transitions by formula and due date

### Story 5.3 Debt aging and scheduler

- DB tables: `debts`, `debt_events`, `system_settings`, `audit_logs`
- APIs: debt evaluation jobs and debt query surfaces
- Rules: daily aging recalculation, bucket assignment (`0-7`, `8-30`, `31-60`, `61+`)

### Story 5.4 Write-off governance

- DB tables: `debts`, `debt_events`, `users`, `audit_logs`
- APIs: Write Off Debt
- Rules: manager-only authorization, mandatory reason, write-off evidence persistence

### Story 5.5 Cancellation settlement and prepayment disposition

- DB tables: `job_settlements`, `payment_transactions`, `customer_credits`, `jobs`, `audit_logs`
- APIs: Finalize Settlement and Close Job
- Rules: cancellation settlement snapshot, required refund-or-credit disposition before closure

## Epic 6: Queue, Reporting, Operational Control

### Story 6.1 Priority queue ordering service

- DB tables: `jobs`, `queue_events`, `system_settings`, `audit_logs`
- APIs: Get Priority Queue
- Rules: deterministic sorting by priority, approval timestamp, creation timestamp

### Story 6.2 High-load mode and emergency preemption

- DB tables: `jobs`, `queue_events`, `system_settings`, `audit_logs`
- APIs: Execute Emergency Preemption, Update Operations Config
- Rules: high-load threshold handling, preemption reason and impacted-job traceability

### Story 6.3 Core operations dashboard metrics

- DB tables: `jobs`, `work_logs`, `rework_cycles`, `queue_events`, `audit_logs`
- APIs: dashboard/reporting query endpoints
- Rules: near-real-time operational visibility with state-consistent metrics

### Story 6.4 Financial reporting outputs

- DB tables: `invoices`, `payment_transactions`, `debts`, `debt_events`, `job_settlements`, `audit_logs`
- APIs: financial reporting query endpoints
- Rules: report totals reconcile with immutable ledgers and debt formula

### Story 6.5 Cross-cutting audit observability

- DB tables: `audit_logs`
- APIs: Query Audit Logs
- Rules: correlation by `request_id`, investigation-ready filters, immutable event history

### Story 6.6 Configuration and policy management governance

- DB tables: `system_settings`, `audit_logs`
- APIs: Update System Settings, Update Operations Config
- Rules: privileged access only, audited policy changes, safe runtime defaults

### Story 6.7 Audit query and investigation readiness

- DB tables: `audit_logs`, related entity tables for forensic joins
- APIs: Query Audit Logs
- Rules: complete actor/action/status trace, blocked and failed events retained

## Implementation Sequence Guidance

1. Epic 1 foundation and invariants
2. Epic 2 estimate/change controls
3. Epic 3 execution/material ledgers
4. Epic 4 QC/rework loops
5. Epic 5 immutable finance and debt lifecycle
6. Epic 6 queue/reporting/audit operations
