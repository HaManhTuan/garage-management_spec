# System Overview

## Purpose

Garage Management is an operations and financial-control platform for repair workshop workflows, from intake through estimate approval, execution, quality control, customer acceptance, payment, debt, and closure.

The system is designed to ensure:

- deterministic workflow progression,
- strict estimate and approval traceability,
- immutable financial ledgers,
- full auditability of operational and financial actions.

## Core Business Flows

### 1) Intake and Job Creation

- Create or identify customer and vehicle.
- Create job with unique `job_code` and initial state `Created`.
- Record initial state history and audit record in the same transaction.

### 2) Estimation and Approval

- Create estimate revisions with strictly increasing `revision_no`.
- Capture customer approval only for the latest estimate revision.
- Mark stale approvals as superseded when newer revisions exist.

### 3) Execution and Change Governance

- Assign exactly one active primary worker before entering `In Progress`.
- Log work and materials through append-only event ledgers.
- For significant cost increases, require new customer approval unless emergency safety override is used.

### 4) QC, Acceptance, and Rework

- Internal QC and customer acceptance are separate mandatory checkpoints.
- Any QC failure or customer rejection routes to `Rework`.
- Rework cycles are categorized and escalated by policy thresholds.

### 5) Financial Finalization and Closure

- Compute invoice from actual labor and consumed materials.
- Record payments as immutable transactions (corrections are additive adjustments).
- Manage debt lifecycle (`Active`, `Overdue`, `Settled`, `Written Off`) and settlement.
- Close job only after settlement obligations are resolved.

## High-Level Architecture

### Domain Modules

- Identity and RBAC
- Master Data (Customers, Vehicles)
- Job Lifecycle and State Machine
- Estimation and Change Management
- Execution and Material Ledgers
- QC, Acceptance, Rework
- Financial Ledger, Debt, Settlement
- Queue and Operational Controls
- Audit and Observability

### Data and Integrity Model

- PostgreSQL as source of truth.
- Critical business invariants enforced in both service logic and database constraints/triggers.
- Mutation commands require `request_id` for idempotency.
- Concurrency control combines row locks (`FOR UPDATE`) and optimistic version checks.

### Contract Layer

- API-first architecture with module-scoped endpoints.
- All state transitions, estimate approvals, and financial mutations must go through service APIs.
- Direct table mutation outside service contracts is prohibited.

## Key Constraints

### Workflow State Machine

- Only transitions defined in transition rules are allowed.
- `Closed` is terminal and immutable for workflow transitions.
- Entering `In Progress` requires approved estimate and active primary worker.

### Estimate Integrity

- Revision numbers are monotonic per job.
- Approval must reference latest revision.
- Newer revisions supersede previous approvals and force re-approval.

### Financial Integrity

- Payment records are immutable (no update/delete).
- Debt formula must hold: `outstanding = principal - paid - approved_credit`.
- Cancellation after consumption requires settlement snapshot.
- Prepayment disposition (refund or credit) is mandatory before final closure.

### Audit and Traceability

- Every critical mutation must produce auditable actor, action, status, and correlation (`request_id`).
- Blocked and failed commands are auditable events, not silent failures.
