# Domain Model Guide

## Domain Scope

This guide defines business entities, relationships, and invariants for workflow, execution, and finance.

## Entity Groups

### Identity and Access

- `users`: operators, workers, managers, owners.
- `roles`: permission categories.
- `user_roles`: many-to-many role assignments with assignment audit fields.

### Master Data

- `customers`: customer profiles and contact metadata.
- `vehicles`: unique vehicle identities by `plate_number`.
- `vehicle_customer_history`: time-bound ownership/association history requiring confirmation actor.

### Workflow Configuration

- `job_states`: valid workflow states.
- `job_state_transition_rules`: allowed transition graph and reason requirements.
- `system_settings`: runtime policy thresholds and operational configuration.

### Job Core

- `jobs`: root aggregate for business workflow.
- `job_state_history`: append-only transition timeline.
- `job_worker_assignments`: assignment history with active/inactive windows.

### Estimation and Approval

- `estimates`: versioned job estimates.
- `estimate_lines`: labor/material estimate line items.
- `estimate_approvals`: customer approval records with supersession tracking.
- `change_requests`: scoped revisions and cost delta governance.
- `emergency_overrides`: safety-critical authorization with strict 24-hour confirmation deadline.

### Execution and Materials

- `work_logs`: labor event ledger, finalizable entries.
- `materials`: material catalog.
- `material_purchase_events`: purchase ledger.
- `material_purchase_adjustments`: returns/corrections with approval metadata.
- `material_consumption_events`: consumed-material ledger (billing source of truth).

### Quality and Rework

- `qc_checks`: internal quality checks.
- `customer_acceptances`: external acceptance checkpoints.
- `rework_cycles`: categorized rework loops and incremental costs.
- `rework_escalations`: policy-driven escalation evidence.

### Financial Domain

- `invoices`: one invoice per job, formula-constrained totals.
- `payment_transactions`: immutable append-only payment ledger.
- `customer_credits`: overpayment/credit disposition tracking.
- `debts`: debt status, due date, aging, and write-off governance.
- `debt_events`: debt state and amount evolution timeline.
- `job_settlements`: cancellation/final settlement snapshots.

### Queue and Audit

- `queue_events`: priority/preemption/load-mode operational events.
- `audit_logs`: cross-domain action trace with actor, reason, before/after snapshots, and request correlation.

## Relationship Model (Plain Language)

- A customer has many jobs.
- A vehicle has many jobs.
- A vehicle and customer relationship is historical and time-scoped.
- A job has many state history entries, estimates, work logs, material events, QC checks, acceptance records, payments, and queue events.
- A job has one invoice, one debt record, and one settlement record.
- A job has many worker assignments over time, but only one active primary worker at a time.
- An estimate has many estimate lines and approval history, but only one active non-superseded approval for an estimate revision.

## Mapping to ERD Tables

Primary aggregate root:

- Job aggregate: `jobs` + all job-scoped operational and financial tables.

Supporting aggregates:

- Customer/Vehicle aggregate: `customers`, `vehicles`, `vehicle_customer_history`.
- Identity aggregate: `users`, `roles`, `user_roles`.
- Policy aggregate: `job_states`, `job_state_transition_rules`, `system_settings`.

Audit boundary:

- Every command touching job, estimate, state, payment, debt, queue, or config must write `audit_logs`.

## Critical Invariants

1. Exactly one active primary worker per job:

- Enforced by partial unique index on `job_worker_assignments` for active `PRIMARY`.

1. Valid state transitions only:

- Enforced via transition rules and transition validation triggers/service checks.

1. `Closed` workflow immutability:

- No further workflow transition after closure.

1. `In Progress` entry prerequisites:

- Approved estimate must exist.
- Active primary worker must exist.

1. Estimate revision monotonicity:

- `revision_no` strictly increases per job.

1. Approval freshness:

- Approval targets only the latest estimate revision.

1. Payment immutability:

- `payment_transactions` rows cannot be updated or deleted.
- Corrections are additive adjustments referencing prior transaction.

1. Debt formula correctness:

- `outstanding = principal - paid - approved_credit`.
- Negative outstanding values are invalid.

1. Material billing integrity:

- Invoice material totals must come from consumed materials, not purchased totals.

1. Cross-job scope safety:

- Composite foreign keys prevent mismatched job/financial or job/estimate references.
