---
stepsCompleted:
  - step-01-validate-prerequisites
  - step-02-design-epics
  - step-03-create-stories
  - step-04-final-validation
inputDocuments:
  - _bmad-output/planning-artifacts/prd.md
---

# garage-management - Epic Breakdown

## Overview

This document provides the complete epic and story breakdown for garage-management, decomposing the requirements from the PRD into implementable stories for direct development execution.

## Requirements Inventory

### Functional Requirements

FR1: Create, update, search, and view jobs with unique Job ID and enforce the defined lifecycle states.  
FR2: Capture and manage customer and vehicle records with job history linkage.  
FR3: Create estimate revisions, capture customer approval, and enforce estimate version integrity.  
FR4: Log execution work and material usage with worker attribution and timestamps.  
FR5: Manage scope changes with significant-cost threshold evaluation and customer approval workflow.  
FR6: Execute separated internal QC and customer acceptance flow with rework iterations.  
FR7: Enforce primary worker ownership and supporting worker collaboration model.  
FR8: Record immutable payment transactions and compute payment status.  
FR9: Track debt lifecycle (`Active`, `Overdue`, `Settled`, `Written Off`) with aging buckets and recalculation rules.  
FR10: Track purchased vs consumed materials and apply invoice cost rules.  
FR11: Manage priority queue and high-load preemption behavior with deterministic ordering.  
FR12: Preserve full audit trail for major operations and authorization failures.  
FR13: Handle cancellation settlement, prepayment refund/credit decision, and closure constraints.  
FR14: Produce operational and financial reporting (revenue, status, debt aging, material costs).

### NonFunctional Requirements

NFR1: Usability - low-friction workflow with minimal required fields per step.  
NFR2: Performance - near real-time updates for common operational actions.  
NFR3: Reliability - no data loss for jobs, payments, debt, materials, and audit logs.  
NFR4: Scalability - support parallel jobs and multi-worker operation growth.  
NFR5: Security - role-based access control for sensitive actions.  
NFR6: Traceability - immutable, complete auditability for major business actions.

### Additional Requirements

- Enforce optimistic locking on concurrent state transitions and estimate revisions.  
- Maintain immutable workflow for `Closed` jobs; corrections use adjustment records only.  
- Daily scheduled debt state recalculation at local midnight plus on mutation events.  
- Scheduled reminder and escalation jobs for pending customer acceptance and overdue emergency override confirmations.  
- Query-efficient audit retrieval for investigations by job, actor, action type, and time range.  
- Configurable operational thresholds:
  - Significant cost absolute threshold (default `1,000,000 VND`)
  - Significant cost percentage threshold (default `10%`)
  - Rework escalation thresholds (`2` alert, `3` mandatory review)
  - High-load concurrent slot capacity (default `10`)
- Emergency override must capture manager reason and require post-facto customer confirmation within 24 hours.

### UX Design Requirements

No dedicated UX specification was provided in planning artifacts. UX work is constrained to PRD NFR usability requirements.

### FR Coverage Map

- FR1, FR3 -> Epic 1, Epic 2  
- FR2 -> Epic 1  
- FR4, FR7 -> Epic 3  
- FR5 -> Epic 2, Epic 3  
- FR6 -> Epic 4  
- FR8, FR9, FR13 -> Epic 5  
- FR10 -> Epic 3, Epic 5  
- FR11 -> Epic 6  
- FR12 -> Epic 1 to Epic 6 (cross-cutting)  
- FR14 -> Epic 6  
- Additional (Concurrency, Reminder, Config, Audit Queryability) -> Epic 1, Epic 4, Epic 6

## Epic List

1. Epic 1: Foundation, Master Data, and Job Lifecycle Control  
2. Epic 2: Estimation, Approval, and Change Governance  
3. Epic 3: Execution, Worker Ownership, and Material Logging  
4. Epic 4: Quality Control, Customer Acceptance, and Rework Management  
5. Epic 5: Payments, Debt Lifecycle, and Cancellation Settlement  
6. Epic 6: Queue Operations, Reporting, and Operational Control

## Epic 1: Foundation, Master Data, and Job Lifecycle Control

Establish core entities, permissions, and deterministic workflow state engine so all downstream business features execute on reliable process foundations.

### Story 1.0: Authentication foundation

As a garage system user,  
I want secure login, token refresh, and logout flows,  
So that access to operational and financial functions is identity-verified and session-safe.

**Acceptance Criteria:**

**Given** an active user with valid credentials  
**When** user submits login request  
**Then** system issues short-lived access token and refresh token bound to user/session metadata  
**And** logs authentication success with actor, timestamp, and request correlation ID.  
**Given** invalid credentials or locked account  
**When** login is attempted  
**Then** system denies access with generic error response and logs failed authentication attempt.  
**Given** a valid refresh token  
**When** user requests token refresh  
**Then** system rotates refresh token, returns a new access token pair, and invalidates prior refresh token lineage by policy.  
**Given** a user logout request with active session  
**When** logout succeeds  
**Then** system revokes active refresh token/session and future refresh attempts for that token are rejected.  
**Given** repeated failed login attempts beyond configured threshold  
**When** threshold is reached  
**Then** account is temporarily locked and unlock event requires authorized actor or policy timeout.

### Story 1.1: Role and permission baseline

As a garage owner,  
I want role-based permissions for sensitive operations,  
So that only authorized users can approve costs, close jobs, and write off debt.

**Acceptance Criteria:**

**Given** predefined roles (`Owner/Manager`, `Technician/Worker`, `Reception`)  
**When** a user requests a restricted action  
**Then** the system authorizes only allowed roles  
**And** logs authorization failures with actor, action, timestamp.

### Story 1.2: Customer and vehicle master data

As a receptionist,  
I want to capture and search customer and vehicle profiles,  
So that intake and historical lookup are consistent.

**Acceptance Criteria:**

**Given** intake form is submitted with required customer and vehicle fields  
**When** data is valid  
**Then** customer and vehicle records are persisted and linkable to jobs  
**And** duplicate plate handling requires explicit job-level customer confirmation.

### Story 1.3: Job creation and unique identity

As a receptionist,  
I want to create a new job with mandatory minimum data,  
So that every repair request is traceable.

**Acceptance Criteria:**

**Given** required intake fields are complete  
**When** user creates a job  
**Then** system generates exactly one unique Job ID and creation timestamp  
**And** sets state to `Created`.

### Story 1.4: State machine enforcement service

As a system engineer,  
I want state transitions validated against allowed transition matrix,  
So that workflow integrity is guaranteed.

**Acceptance Criteria:**

**Given** any state transition request  
**When** transition is not in allowed map  
**Then** request is rejected  
**And** audit event stores actor, source state, target state, reason.

### Story 1.5: On-hold and closure immutability safeguards

As a manager,  
I want strict safeguards for `On Hold` resume and `Closed` immutability,  
So that unauthorized or invalid reopen flows cannot occur.

**Acceptance Criteria:**

**Given** a job in `On Hold`  
**When** resume is requested to `In Progress`  
**Then** latest valid approval must exist or transition is blocked  
**And** hold/resume reason must be captured.  
**Given** a job in `Closed`  
**When** workflow transition is requested  
**Then** transition is denied and only adjustment process is allowed.

### Story 1.6: Command idempotency and optimistic concurrency guard

As a system engineer,  
I want all state-changing commands to be idempotent and version-checked,  
So that concurrent requests cannot cause silent duplicate writes or lost updates.

**Acceptance Criteria:**

**Given** two concurrent transition or approval requests for the same job  
**When** both attempt to commit  
**Then** only one request succeeds based on optimistic version check  
**And** the rejected request is recorded as conflict in audit with request correlation ID.  
**Given** a client retries the same command with the same idempotency key  
**When** command was already committed  
**Then** system returns prior result without duplicate financial/workflow mutation.

## Epic 2: Estimation, Approval, and Change Governance

Deliver robust estimate lifecycle and enforceable customer approval controls to eliminate pricing ambiguity and silent scope inflation.

### Story 2.1: Estimate revision model

As a technician,  
I want to create versioned estimates,  
So that every quote revision is auditable and approved against a specific version.

**Acceptance Criteria:**

**Given** a job in estimation phase  
**When** estimate lines are saved  
**Then** system creates monotonically increasing revision number  
**And** stores labor/material totals per revision.

### Story 2.2: Customer estimate approval capture

As a manager,  
I want to capture explicit customer approval metadata,  
So that approved scope and pricing are legally and operationally clear.

**Acceptance Criteria:**

**Given** estimate revision is current latest version  
**When** customer approves  
**Then** system records approval actor/time/channel/note  
**And** sets job state to `Approved`.

### Story 2.3: Stale approval prevention

As a system engineer,  
I want to reject approvals on outdated estimate revisions,  
So that only latest scope can be approved.

**Acceptance Criteria:**

**Given** a newer estimate revision exists  
**When** approval is submitted for an older revision  
**Then** approval is rejected  
**And** system instructs approval on latest revision.

### Story 2.4: Significant-cost change rule engine

As a manager,  
I want automatic significant-change evaluation,  
So that approval is required only when cost delta exceeds enforceable thresholds.

**Acceptance Criteria:**

**Given** revised estimate is created during execution  
**When** delta is computed as `revised_estimate_total - latest_approved_estimate_total`  
**Then** significant change is true if delta > 0 and absolute or percentage threshold is met  
**And** thresholds are configurable by owner role only.

### Story 2.5: Change approval gate and emergency override

As a manager,  
I want non-safety expansion work blocked until change approval, with controlled emergency override,  
So that urgent safety work is possible without losing governance.

**Acceptance Criteria:**

**Given** significant change without customer approval  
**When** non-safety expansion work is attempted  
**Then** system blocks progression for expanded scope  
**And** requires customer approval record.  
**Given** emergency override is applied  
**When** safety-critical work continues  
**Then** manager reason is mandatory  
**And** customer confirmation must be captured within 24 hours.

## Epic 3: Execution, Worker Ownership, and Material Logging

Enable multi-worker execution with clear ownership, deterministic logs, and financially accurate material tracking.

### Story 3.1: Primary and supporting worker assignment

As a manager,  
I want one active primary worker and optional supporting workers on each job,  
So that accountability is unambiguous.

**Acceptance Criteria:**

**Given** an active job  
**When** assignment is saved  
**Then** exactly one primary worker is active  
**And** supporting workers can be assigned without changing primary ownership.

### Story 3.2: Assignment history and reassignment audit

As a manager,  
I want reassignment history preserved,  
So that responsibility changes remain traceable.

**Acceptance Criteria:**

**Given** primary reassignment is confirmed  
**When** system persists assignment  
**Then** old/new assignee, effective timestamp, and actor are recorded  
**And** historical timeline remains immutable.

### Story 3.3: Execution worklog events

As a worker,  
I want to log performed work items with timestamps,  
So that labor history supports QC and final costing.

**Acceptance Criteria:**

**Given** job is in `In Progress`  
**When** worker submits worklog  
**Then** system stores worker attribution, timestamp, and work detail  
**And** retains full chronology.

### Story 3.4: Purchased vs consumed material ledger

As a manager,  
I want separate purchased and consumed material records,  
So that internal purchasing cost and billable consumption are not conflated.

**Acceptance Criteria:**

**Given** a material purchase event and consumption event  
**When** both are recorded  
**Then** system stores them as separate ledgers  
**And** invoice calculation uses consumed quantities only by default.

### Story 3.5: Material discrepancy controls

As a manager,  
I want closure blocked when consumption exceeds purchases unless approved override exists,  
So that cost leakage and data errors are prevented.

**Acceptance Criteria:**

**Given** consumed quantity exceeds purchased quantity for any material  
**When** closure is attempted  
**Then** system blocks closure  
**And** requires discrepancy resolution or manager override note.

## Epic 4: Quality Control, Customer Acceptance, and Rework Management

Separate internal quality assurance from customer validation and enforce policy-based rework tracking and escalation.

### Story 4.1: Internal QC checkpoint

As a QC operator,  
I want a dedicated internal QC gate before customer handoff,  
So that defects are caught before customer acceptance.

**Acceptance Criteria:**

**Given** execution is complete  
**When** job is submitted for QC  
**Then** state becomes `Pending Internal QC`  
**And** QC result record is mandatory.

### Story 4.2: Customer acceptance checkpoint

As a manager,  
I want customer acceptance tracked separately from internal QC,  
So that completion depends on explicit customer validation.

**Acceptance Criteria:**

**Given** internal QC passes  
**When** customer decision is captured  
**Then** accepted jobs move to `Completed`  
**And** rejected jobs move to `Rework` with reason.

### Story 4.3: Rework categorization and costing

As a manager,  
I want every rework cycle categorized as free, paid, or goodwill,  
So that billing policy is enforceable.

**Acceptance Criteria:**

**Given** a new rework iteration  
**When** iteration is created  
**Then** category must be one of `Free Warranty Rework`, `Paid Scope Expansion`, `Goodwill Rework`  
**And** reason plus additional effort/cost are required.

### Story 4.4: Rework escalation automation

As a manager,  
I want automated escalation on repeated rework,  
So that recurring quality issues are reviewed quickly.

**Acceptance Criteria:**

**Given** rework count reaches configured alert threshold  
**When** threshold condition is met  
**Then** system raises escalation alert  
**And** mandatory manager review is required at configured mandatory threshold.

### Story 4.5: Acceptance delay reminders and escalation

As a manager,  
I want automated reminders for jobs waiting customer acceptance too long,  
So that completed work does not stall and cashflow is not silently delayed.

**Acceptance Criteria:**

**Given** a job remains in `Pending Customer Acceptance` beyond configured reminder threshold  
**When** scheduler runs  
**Then** reminder event is generated and logged with job and customer context.  
**Given** reminder count reaches escalation threshold  
**When** escalation condition is met  
**Then** manager escalation event is created and visible in operations dashboard.

## Epic 5: Payments, Debt Lifecycle, and Cancellation Settlement

Implement financial controls for immutable payments, debt lifecycle management, and settlement-safe cancellation/closure.

### Story 5.1: Immutable payment ledger

As an accountant role,  
I want all payments recorded as immutable transactions,  
So that financial history is trustworthy and auditable.

**Acceptance Criteria:**

**Given** payment is submitted  
**When** transaction is saved  
**Then** method, amount, actor, timestamp are immutable  
**And** corrections can only be additive adjustment entries.

### Story 5.2: Debt record creation and status automation

As a manager,  
I want automatic debt creation and status transitions on partial payment,  
So that receivables are never lost.

**Acceptance Criteria:**

**Given** cumulative paid amount is less than final total  
**When** payment posts  
**Then** debt record is created/updated with default due date 30 days if missing  
**And** state is evaluated as `Active`/`Overdue`/`Settled`/`Written Off` by rule.

### Story 5.3: Debt aging and scheduler

As a manager,  
I want debt aging recalculated daily and on financial mutations,  
So that aging reports stay accurate.

**Acceptance Criteria:**

**Given** debt records exist  
**When** midnight scheduler runs or debt/payment mutation occurs  
**Then** overdue days and bucket (`0-7`, `8-30`, `31-60`, `61+`) are recalculated deterministically  
**And** report snapshots match recalculated values.

### Story 5.4: Write-off governance

As an owner,  
I want write-off restricted to authorized roles with mandatory reason,  
So that debt forgiveness is controlled.

**Acceptance Criteria:**

**Given** write-off is requested  
**When** actor lacks permission or reason is missing  
**Then** request is blocked  
**And** authorization attempt is audited.

### Story 5.5: Cancellation settlement and prepayment disposition

As a manager,  
I want cancellation to enforce partial settlement and refund/credit decision,  
So that closure remains financially consistent.

**Acceptance Criteria:**

**Given** job is cancelled after labor/material consumption  
**When** cancellation is submitted  
**Then** system auto-generates settlement summary (consumed labor, consumed material, payments, outstanding/refund, approver)  
**And** closure is blocked until refund-or-credit disposition is captured for any prepayment.

## Epic 6: Queue Operations, Reporting, and Operational Control

Support high-throughput operations with deterministic prioritization, load behavior, and actionable reporting.

### Story 6.1: Priority queue ordering service

As a manager,  
I want jobs ordered by deterministic priority logic,  
So that operations stay predictable under load.

**Acceptance Criteria:**

**Given** multiple jobs are waiting for execution  
**When** queue order is computed  
**Then** sort order is priority (`Emergency`, `High`, `Normal`, `Low`) then approval timestamp then creation timestamp  
**And** ordering is reproducible for same input set.

### Story 6.2: High-load mode and emergency preemption

As a manager,  
I want high-load controls and emergency preemption,  
So that urgent work is handled without losing operational traceability.

**Acceptance Criteria:**

**Given** `In Progress + waiting queue` exceeds configured concurrent slot capacity  
**When** high-load mode is active  
**Then** new low-priority jobs get reschedule suggestion  
**And** emergency preemption logs impacted jobs, actor, reason, timestamps.

### Story 6.3: Core operations dashboard metrics

As an owner,  
I want job status and cycle-time visibility,  
So that I can track throughput and bottlenecks.

**Acceptance Criteria:**

**Given** operational data exists  
**When** dashboard loads selected period  
**Then** it shows job count by status and cycle-time metrics  
**And** values reflect latest committed data.

### Story 6.4: Financial reporting outputs

As an owner,  
I want revenue, material-cost, and debt-aging reports,  
So that I can manage cashflow and margin.

**Acceptance Criteria:**

**Given** reporting period is selected  
**When** report is generated  
**Then** revenue equals sum of immutable payment entries for period  
**And** debt records appear in exactly one aging bucket.

### Story 6.5: Cross-cutting audit observability

As a senior engineer,  
I want consistent audit event schema across all major operations,  
So that incident tracing and compliance checks are reliable.

**Acceptance Criteria:**

**Given** major operation occurs (state change, approval, payment, write-off, override)  
**When** action succeeds or fails  
**Then** audit event includes actor, action type, before/after values if applicable, reason/note, timestamp  
**And** events are queryable by job ID and time range.

### Story 6.6: Configuration and policy management governance

As an owner,  
I want controlled configuration management for operational thresholds and policy toggles,  
So that behavior changes are safe, auditable, and immediately enforceable.

**Acceptance Criteria:**

**Given** a configuration change request for threshold or policy setting  
**When** actor is unauthorized or value is invalid  
**Then** system blocks update and logs the attempt with validation reason.  
**Given** a valid authorized configuration update  
**When** change is committed  
**Then** old/new values, actor, timestamp, and effective version are stored in audit.

### Story 6.7: Audit query and investigation readiness

As an auditor,  
I want fast filtered audit queries with stable semantics,  
So that incident investigations and compliance checks are reliable under production load.

**Acceptance Criteria:**

**Given** an investigation query by job, actor, action type, and time window  
**When** audit data is requested  
**Then** query completes within operational SLA on production-scale data  
**And** results are deterministic and exportable without missing blocked actions.

## Sprint Priority Plan (1/2/3)

### Sprint 1 - Foundation + Core Operational Flow (Must Have)

**Sprint Goal:** Deliver end-to-end happy path from intake -> approval -> execution -> QC -> completion on a stable permissioned workflow backbone.

**Include Epics/Stories:**

- Epic 1: Story 1.0, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6
- Epic 2: Story 2.1, 2.2, 2.3
- Epic 3: Story 3.1, 3.2, 3.3
- Epic 4: Story 4.1, 4.2
- Epic 6: Story 6.5 (audit schema baseline)

**Why First:**

- Unblocks all downstream financial and queue logic.
- Ensures workflow/state integrity before advanced behaviors.
- Provides minimum usable workshop operation.

**Sprint Exit Criteria:**

- Job can move validly from `Created` to `Completed` with strict state checks.
- Primary/supporting worker model is enforced.
- Internal QC and customer acceptance are separated and functional.
- Estimate approval is version-safe (no stale approval).
- Concurrent command conflicts are blocked deterministically with idempotent replay safety.

### Sprint 2 - Financial Control + Governance (Should Have)

**Sprint Goal:** Lock down cost control, payment integrity, debt tracking, and cancellation settlement to prevent revenue leakage.

**Include Epics/Stories:**

- Epic 2: Story 2.4, 2.5
- Epic 3: Story 3.4, 3.5
- Epic 4: Story 4.3, 4.4, 4.5
- Epic 5: Story 5.1, 5.2, 5.3, 5.4, 5.5

**Why Second:**

- Depends on Sprint 1 lifecycle and audit backbone.
- Converts operational flow into financially enforceable system.
- Addresses high-risk business pain points (cost creep, debt leakage, settlement disputes).

**Sprint Exit Criteria:**

- Significant-cost changes are auto-gated by threshold rule.
- Payment ledger is immutable with additive adjustments only.
- Debt lifecycle and aging are automated and accurate.
- Cancellation with prepayment cannot close without refund/credit disposition.

### Sprint 3 - Scale and Operational Optimization (Could Have / Scale Ready)

**Sprint Goal:** Optimize throughput and management visibility under high load.

**Include Epics/Stories:**

- Epic 6: Story 6.1, 6.2, 6.3, 6.4, 6.6, 6.7

**Why Third:**

- Queue optimization and advanced reporting are most valuable after stable core and finance controls exist.
- Uses complete data generated by Sprints 1-2.

**Sprint Exit Criteria:**

- Deterministic queue ordering is active in production logic.
- High-load mode and emergency preemption operate with full traceability.
- Operational and financial reports are accurate against immutable ledgers.
- Configuration changes are governed and fully audited.
- Audit queries meet investigation performance and completeness requirements.

### Dependency Notes

- Story 6.5 is intentionally in Sprint 1 as cross-cutting audit foundation.
- Story 2.4/2.5 requires Story 2.1-2.3 complete.
- Story 5.2/5.3 depends on Story 5.1 immutable ledger.
- Story 6.3/6.4 depend on stable data from Sprints 1-2.
- Story 1.6 is prerequisite for robust conflict handling across all mutation-heavy stories.
- Story 4.5 depends on Story 4.2 acceptance state and scheduler framework from Story 5.3.
- Story 6.6 policy governance must precede tuning of threshold-driven automations.
