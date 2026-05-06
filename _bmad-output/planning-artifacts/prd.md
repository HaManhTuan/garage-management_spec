---
title: Product Requirements Document (PRD)
project: garage-management
version: 1.1
status: Draft
author_role: BMAD Product Manager
source_documents:
  - docs/business/workshop-overview.md
  - docs/business/current-workflow.md
  - docs/business/pain-points.md
  - docs/business/scaled-workflow.md
---

# Product Requirements Document

## 1) Product Overview

### 1.1 Product Name
Garage Management System (Truck Repair Workshop)

### 1.2 Vision
Transform a memory-based, single-owner workshop into a structured, scalable operation that can manage multiple concurrent jobs, workers, costs, and customer payments with high transparency.

### 1.3 Business Objectives
- Standardize end-to-end workflow from intake to closure.
- Improve pricing transparency and customer trust.
- Prevent financial leakage by tracking labor, materials, and debts.
- Enable multi-worker operations and higher job throughput.
- Build a reliable historical dataset for decisions and service quality.

### 1.4 Problem Statement
Current operations are informal and manual, creating high risk in job confusion, debt loss, cost uncertainty, and operational bottlenecks. Scaling beyond low volume and one operator is not sustainable without structured data and process support.

## 2) Scope

### 2.1 In Scope (MVP)
- Job lifecycle management (create, estimate, approve, execute, internal QC, customer acceptance, complete, close).
- Customer and vehicle records.
- Work log and material usage tracking per job.
- Price estimation and final cost calculation.
- Payment collection (full/partial) and debt tracking.
- Worker assignment and basic role separation.
- Job history and core reporting metrics.

### 2.2 Out of Scope (Current Release)
- Online booking and scheduling optimization.
- Automated parts inventory forecasting.
- Payroll management.
- Advanced accounting integrations.
- Mobile app native features (unless done as web-responsive UX).

## 3) Users and Roles

### 3.1 Primary Users
- **Garage Owner/Manager**: controls pricing, approvals, payments, debt, and oversight.
- **Technician/Worker**: performs inspections and repairs, logs work and materials.
- **Reception (optional role split)**: captures customer and job intake data.

### 3.2 Secondary Stakeholder
- **Customer**: reviews estimate, approves additional costs, validates completed work, pays or defers payment.

## 4) User Flows

### Flow A: Job Intake and Creation
1. Reception/Owner starts a new job at customer arrival.
2. Enter required customer and vehicle information.
3. Enter complaint/problem description.
4. System generates unique Job ID and creation timestamp.
5. Job state is set to `Created`.
6. Manager assigns a primary responsible worker before work starts.

### Flow B: Inspection, Estimation, and Approval
1. Technician/Owner inspects vehicle.
2. Add initial work items and estimated materials.
3. System calculates estimated labor, material, and total.
4. State moves to `Estimated`.
5. Customer reviews estimate and approval terms.
6. If customer approves, state moves to `Approved`.
7. If not approved, job is `On Hold` or `Cancelled`.

### Flow C: Execution and Change Handling
1. Manager assigns one or more workers and priority.
2. Workers perform repair and continuously log actual work/materials.
3. If new issue discovered, create scope change entry with revised estimate.
4. System evaluates cost delta against "significant change" threshold.
5. If significant, customer approval is required before non-safety work continues.
6. Work continues until repair completion.
7. State moves to `Pending Internal QC`.

### Flow D: QC, Rework, and Completion
1. Internal QC checks completion quality.
2. If internal QC fails, state returns to `Rework`.
3. If internal QC passes, state moves to `Pending Customer Acceptance`.
4. Customer validates outcome.
5. If customer rejects, system reopens execution as rework iteration.
6. If accepted, state moves to `Completed`.

### Flow E: Payment and Debt Management
1. System calculates final actual cost breakdown.
2. Customer pays full or partial amount.
3. If partial, remaining amount becomes debt with due date and aging bucket.
4. Payment state updated to `Paid`, `Partially Paid`, or `Unpaid`.
5. Job closes with state `Closed` and stored history.

## 5) Functional Requirements (Feature List)

### 5.1 Job Management
- Create, update, search, and view jobs with unique Job ID.
- Track job statuses: `Created`, `Estimated`, `Approved`, `In Progress`, `Pending Internal QC`, `Pending Customer Acceptance`, `Rework`, `Completed`, `Closed`.
- Support optional states: `On Hold`, `Cancelled`.
- Maintain timestamps for key transitions.
- Enforce a valid state transition map (see Section 6.1).

### 5.2 Customer and Vehicle Management
- Store customer profile (name, phone, optional address/notes).
- Store vehicle profile (plate number, type, optional model/details).
- Link customers and vehicles to all related jobs.
- Display historical jobs by customer and vehicle.

### 5.3 Estimation and Pricing
- Create initial estimate with labor and material components.
- Show estimate total and revision history.
- Capture customer approval for initial estimate.
- Flag estimate as potentially variable due to discovered issues.

### 5.4 Repair Execution Logging
- Record performed work items by worker and timestamp.
- Record actual materials used (name, quantity consumed, unit cost, total cost).
- Track difference between estimated vs actual values.
- Support concurrent active jobs and multi-worker assignment.
- Assign exactly one primary responsible worker per job while allowing supporting workers.

### 5.5 Change Request Management
- Create structured change entries during execution.
- Capture reason, scope delta, cost delta, and approval requirement.
- Require explicit customer approval for significant cost changes based on threshold rule.
- Prevent silent cost inflation without documented justification.

### 5.6 Quality Control and Rework
- Mark jobs as `Pending Internal QC` before customer acceptance.
- Record internal QC result separately from customer acceptance result.
- Log rework cycles with reason, owner, additional effort/cost, and free-vs-paid classification.
- Maintain completion only after acceptance.

### 5.7 Payment and Debt Tracking
- Record payment transactions (cash/bank transfer).
- Support full and partial payments.
- Auto-calculate outstanding debt amount.
- Track debt by customer and job with state, due date, days overdue, and notes.

### 5.8 Reporting and Metrics
- Daily/weekly/monthly revenue summary.
- Job count by status and completion cycle time.
- Material cost totals and cost-to-revenue visibility.
- Outstanding debt report by customer and aging bucket.

### 5.9 Auditability and Traceability
- Show who changed what and when for major actions.
- Retain full job timeline from intake to closure.
- Preserve historical records for repeat customer service.

## 6) Business Rules

### 6.1 Job State Definitions and Allowed Transitions
1. Every repair request must be represented by exactly one Job ID.
2. States are defined as:
   - `Created`: intake recorded; no estimate finalized.
   - `Estimated`: estimate prepared and ready for customer decision.
   - `Approved`: customer approved current estimate.
   - `In Progress`: active execution in workshop.
   - `Pending Internal QC`: work finished and waiting internal quality check.
   - `Pending Customer Acceptance`: internal QC passed; waiting customer validation.
   - `Rework`: corrective work after failed QC or rejected acceptance.
   - `Completed`: customer accepted work outcome and final bill is issued.
   - `Closed`: payment/debt handling finalized for this job cycle.
   - `On Hold`: temporarily paused by customer or manager decision.
   - `Cancelled`: permanently terminated.
3. Allowed transitions only:
   - `Created -> Estimated`
   - `Estimated -> Approved | On Hold | Cancelled`
   - `Approved -> In Progress | On Hold`
   - `In Progress -> Pending Internal QC | On Hold | Cancelled`
   - `Pending Internal QC -> Pending Customer Acceptance | Rework`
   - `Pending Customer Acceptance -> Completed | Rework`
   - `Rework -> Pending Internal QC | On Hold | Cancelled`
   - `Completed -> Closed`
   - `On Hold -> Approved | In Progress | Cancelled` (must log reason and actor; `On Hold -> In Progress` is allowed only if latest approved estimate still exists)
4. Invalid transition attempts must be blocked and logged to audit trail.
5. A job cannot enter `In Progress` without a recorded estimate, approval, and assigned primary worker.

### 6.2 Significant Cost Change Rule
6. "Significant cost change" is triggered when either condition is true:
   - Absolute delta >= configurable amount threshold (default `1,000,000 VND`), OR
   - Relative delta >= configurable percentage threshold (default `10%`) against latest approved estimate total.
6.1 Delta is computed as: `revised_estimate_total - latest_approved_estimate_total`.
6.2 Significant-change approval is required only when delta > 0 and thresholds are met; delta <= 0 does not require extra approval.
7. Thresholds are system settings editable only by owner/manager role.
8. When significant change is triggered, system must:
   - Freeze non-safety billable expansion work.
   - Require new customer approval record (timestamp, actor, channel, note).
9. Safety-critical work may continue under emergency override but must be logged and included in post-facto customer confirmation.
9.1 Emergency override confirmation deadline is within 24 hours of override timestamp.

### 6.3 Rework Policy
10. Every rework iteration must have one category: `Free Warranty Rework`, `Paid Scope Expansion`, or `Goodwill Rework`.
11. Free rework is mandatory when root cause is workshop defect, missed QC issue, or mismatch with approved scope.
12. Paid rework is allowed when customer requests new scope outside the approved scope baseline.
13. Goodwill rework is manager-authorized exception with mandatory reason.
13.1 MVP warranty interpretation: `Free Warranty Rework` is scope-cause based (workshop fault/missed QC/scope mismatch), not time-window based.
14. Rework escalation:
   - Alert after `2` rework cycles (configurable).
   - Mandatory manager review after `3` cycles or if cumulative rework cost exceeds `20%` of approved estimate.

### 6.4 Worker Responsibility Model
15. Each job must have exactly one active primary responsible worker at any time.
16. A job may have zero or more supporting workers.
17. Primary worker responsibilities:
   - Own technical execution status.
   - Ensure work logs and material logs are complete.
   - Lead internal handoff to QC.
18. Supporting worker responsibilities:
   - Log only their own work and material usage.
   - Cannot close job or approve cost changes unless role permission allows.
19. Primary worker reassignment is allowed but must preserve historical assignment timeline.

### 6.5 Debt Lifecycle and Aging
20. Debt states are `Active`, `Overdue`, `Settled`, `Written Off`.
21. Debt state rules:
   - `Active`: outstanding amount > 0 and due date not passed.
   - `Overdue`: outstanding amount > 0 and current date > due date.
   - `Settled`: outstanding amount = 0 after payments/adjustments.
   - `Written Off`: manager-approved uncollectible amount with reason.
22. Debt aging buckets are required: `0-7`, `8-30`, `31-60`, `61+` days overdue.
23. Debt amount must always equal final total minus cumulative paid amount minus approved credits.
24. If payment is partial, debt record creation is mandatory and due date defaults to `30` days unless explicitly set.
24.1 Debt state evaluation runs at least daily at 00:00 local time and on every payment/debt update event.

### 6.6 Priority and Queue Management
25. Priority levels: `Emergency`, `High`, `Normal`, `Low`.
26. Queue ordering rule is deterministic:
   - Primary sort: priority (`Emergency` first).
   - Secondary sort: approval timestamp ascending.
   - Tertiary sort: creation timestamp ascending.
27. High-load mode is triggered when `In Progress + waiting queue` exceeds configurable capacity (default `10` concurrent job slots).
28. In high-load mode:
   - New `Low` priority jobs are auto-suggested for reschedule.
   - `Emergency` jobs can preempt `Normal/Low` jobs not yet started.
   - Preemption must log reason and impacted job IDs.

### 6.7 Material Cost Accuracy Rules
29. Purchased materials and consumed materials must be tracked as separate records.
30. Final invoice material cost uses consumed quantities only.
31. Purchased-but-unused materials are tagged `purchased_not_consumed` and excluded from customer invoice unless explicitly agreed.
32. Returned materials reduce purchased cost and must be logged as adjustment events.

### 6.8 QC and Acceptance Separation
33. Internal QC and customer acceptance are separate mandatory checkpoints.
34. Job cannot move to `Pending Customer Acceptance` until internal QC pass is recorded.
35. Job cannot move to `Completed` until customer acceptance pass is recorded.
36. QC failures and customer rejections both route job to `Rework` with explicit reason code.

### 6.9 Financial Integrity and Permissions
37. Final invoice must be calculated from actual labor and consumed-material records.
38. All payment transactions must be immutable entries; corrections are additive adjustments only.
39. Only authorized roles can approve pricing, close jobs, write off debt, or create goodwill rework.
40. Jobs in `Cancelled` state must preserve cancellation reason, actor, and financial settlement snapshot.
41. System must support multiple active jobs and worker parallelism at all times.

### 6.10 Estimate Version Integrity
42. Each estimate revision must have monotonically increasing revision number per job.
43. Customer approval must reference exactly one estimate revision number.
44. If a newer estimate revision exists after customer approval, previous approval is marked superseded and job must return to `Estimated` for re-approval before billable progression.

### 6.11 Cancellation and Settlement Rules
45. Cancelling a job after any labor/material consumption requires auto-generation of partial settlement summary.
46. If customer prepayment exists at cancellation, refund/credit decision is mandatory before job can be `Closed`.
47. Settlement summary must include consumed labor cost, consumed material cost, payments received, outstanding/refund amount, and approver.

## 7) Edge Cases and Exception Scenarios

1. **Duplicate Vehicle Plate**: Same plate associated with multiple customers over time; system must require explicit job-level customer confirmation.
2. **No Phone Number Available**: Allow temporary customer profile with warning and follow-up requirement.
3. **Estimate Rejected**: Job remains `On Hold` or moves `Cancelled`; cannot enter `In Progress`.
4. **Price Not Confirmed but Urgent Fix Needed**: Allow emergency override with mandatory manager reason, safety scope tag, and post-facto customer confirmation within 24 hours.
5. **Additional Issue Discovered Mid-Repair**: Pause non-safety billable extension until change approval or emergency override.
6. **Customer Unreachable During Change Request**: Job can continue only for safety-critical minimum scope; remaining scope stays blocked pending approval.
7. **Repeated Rework Loops**: Trigger alert after configured threshold and mandatory review after escalation threshold.
8. **Partial Payment Across Multiple Transactions**: System must keep running balance and prohibit negative outstanding value.
9. **Overpayment**: Record as customer credit and require manager action (refund or future offset).
10. **Debt Forgiveness/Write-Off**: Must require explicit manager approval with reason and audit trail.
11. **Concurrent Worker Logging Conflict**: Merge events chronologically and lock finalized entries to avoid data loss.
12. **Material Purchased but Unused**: Track as `purchased_not_consumed`; exclude from invoice by default.
13. **Job Cancelled Mid-Execution**: Preserve consumed materials/labor and generate partial settlement record.
14. **Owner Acts in Multiple Roles**: System must still enforce workflow state transitions and documentation completeness.
15. **High Load Day (Many Walk-ins)**: Queue and priority must avoid losing unstarted jobs and urgent repairs.
16. **Primary Worker Unavailable Mid-Job**: Require reassignment before state transitions beyond current step.
17. **QC Passed but Customer Delays Acceptance**: Job remains `Pending Customer Acceptance`; aging timer and reminder events triggered.
18. **Due Date Missing on Partial Payment**: System auto-assigns default due date and records it in debt audit.
19. **Consumed Quantity Exceeds Purchased Quantity**: Block closure until discrepancy is resolved via purchase adjustment or manager override.
20. **Backdated Payment Entry Attempt**: Allow only with manager permission and mandatory note; audit trail records true entry timestamp.
21. **Stale Estimate Approval**: If customer approves an old estimate revision after a newer revision exists, system must reject approval and require approval on latest revision.
22. **Concurrent State Transition Requests**: If two users attempt conflicting state changes at same time, system must enforce optimistic lock and accept only one transition.
23. **Job Reopened Attempt After Closed**: Closed jobs are immutable for workflow state changes; corrections allowed only via financial adjustment entries and manager-authorized exception log.
24. **Cancellation with Prepayment**: System must force refund-or-credit disposition before allowing closure.

## 8) Non-Functional Requirements

- **Usability**: Low-friction workflow for non-technical users; minimal required fields per step.
- **Performance**: Common job updates should be near real-time for operational flow.
- **Reliability**: No data loss for payments, debt, or job history.
- **Scalability**: Support growth from single operator to multiple workers and parallel jobs.
- **Security/Access**: Role-based access for sensitive actions (pricing approvals, debt adjustments).
- **Traceability**: Persistent audit history for operational and financial actions.

## 9) Success Metrics (Initial KPIs)

- Reduction in job confusion incidents.
- Percent of jobs with complete data (customer, vehicle, estimate, materials, payments).
- Estimate-to-final variance visibility and trend.
- Debt visibility accuracy and debt recovery rate.
- Average job cycle time and throughput under concurrent load.
- Customer dispute rate on pricing/payment.
- Rework rate and rework escalation count.
- Percent of jobs following valid state transitions without override.

## 10) Release Milestones (Suggested)

### Phase 1 (Core Operations)
- Job intake, estimation, execution logs, explicit state machine, worker responsibility model.

### Phase 2 (Financial Control)
- Final costing, payments, debt lifecycle/aging, material purchased-vs-consumed accounting.

### Phase 3 (Scale Enablement)
- Queue prioritization under high load, escalation automation, advanced metrics.

## 11) Assumptions and Dependencies

### Assumptions
- Workshop continues to accept walk-in customers.
- Pricing remains flexible but must be documented.
- Users prioritize speed and simplicity over complex workflows.

### Dependencies
- Clear role permissions definition for owner/worker/reception.
- Configuration screen for threshold values (significant-cost, rework-cycle alert, high-load capacity).
- Standardized naming for work items/material categories.
- Internal policy agreement on free warranty windows (if time-based warranty is introduced in later release).

## 12) Risks and Mitigation

- **Adoption risk**: Users may skip data entry -> enforce minimal required fields and quick forms.
- **Process bypass risk**: Informal habits continue -> lock critical transitions behind mandatory records.
- **Data quality risk**: Inconsistent entries -> use controlled vocabularies where useful.
- **Debt leakage risk**: Deferred payments unmanaged -> dashboard of outstanding debt and due reminders.
- **Queue fairness risk**: High-priority abuse -> require manager-only Emergency assignment and audit monitoring.
- **Cost dispute risk**: Purchased vs consumed confusion -> separate ledgers and explicit invoice calculation rule.

## 13) Open Questions

1. Should default significant change thresholds remain (`1,000,000 VND` OR `10%`) or be adjusted before implementation starts?
2. Should debt due date policy remain fixed at default 30 days for MVP, with customer tiers deferred?
3. Is there a need for supplier/vendor tracking in near-term scope?
4. What is the first report format preferred by owner (daily summary vs job-level dashboard)?

## 14) Acceptance Criteria (Strict Given/When/Then)

### 14.1 Job Intake and Creation
- **AC-INTAKE-01**
  - Given a user with intake permission enters required customer, vehicle, and complaint fields,
  - When the user submits a new job,
  - Then the system creates exactly one unique Job ID, stores creation timestamp, and sets state to `Created`.
- **AC-INTAKE-02**
  - Given required minimum fields are incomplete,
  - When the user attempts to create a job,
  - Then the system blocks submission and highlights all missing required fields.
- **AC-INTAKE-03**
  - Given a job is in `Created`,
  - When no primary responsible worker is assigned,
  - Then the system must block transition to `In Progress`.

### 14.2 Estimation and Approval
- **AC-EST-01**
  - Given a job is in `Created`,
  - When labor and material estimate lines are saved,
  - Then the system sets state to `Estimated` and stores estimate version history.
- **AC-EST-02**
  - Given a job is in `Estimated`,
  - When customer approves the estimate,
  - Then the system records approval actor/time/channel and sets state to `Approved`.
- **AC-EST-03**
  - Given a job is in `Estimated`,
  - When customer rejects estimate,
  - Then the system sets state to `On Hold` or `Cancelled` and requires rejection reason.

### 14.3 State Machine Enforcement
- **AC-STATE-01**
  - Given any job transition request,
  - When requested transition is not listed in Section 6.1 allowed transitions,
  - Then the system blocks transition and writes an audit event containing actor, source state, target state, and timestamp.
- **AC-STATE-02**
  - Given a job is in `Completed`,
  - When user tries to move directly to `In Progress`,
  - Then the system must reject the request as invalid transition.
- **AC-STATE-03**
  - Given a job is in `On Hold`,
  - When user resumes work,
  - Then the system allows only the defined resume paths, requires hold/resume reason logging, and blocks `On Hold -> In Progress` if no valid latest approval exists.

### 14.4 Execution and Change Requests
- **AC-EXEC-01**
  - Given a job is `Approved` with an assigned primary worker,
  - When manager starts execution,
  - Then the system sets state to `In Progress`.
- **AC-EXEC-02**
  - Given a job is in `In Progress`,
  - When worker logs work items/materials,
  - Then each entry is stored with worker identity and timestamp.
- **AC-CHANGE-01**
  - Given a scope change is created during execution,
  - When revised estimate delta is calculated,
  - Then the system calculates `delta = revised - latest_approved` and evaluates significant-change rule using both absolute and percentage thresholds.
- **AC-CHANGE-02**
  - Given delta meets significant-change threshold,
  - When customer approval for change is missing,
  - Then the system blocks non-safety billable expansion work and keeps job non-advancing for expanded scope.
- **AC-CHANGE-04**
  - Given delta is zero or negative,
  - When revised estimate is submitted,
  - Then additional customer approval is not required for price-change compliance.
- **AC-CHANGE-03**
  - Given emergency override is used,
  - When safety-critical work proceeds without prior approval,
  - Then manager reason, override actor, and follow-up customer confirmation record are mandatory within 24 hours.

### 14.5 QC, Customer Acceptance, and Rework
- **AC-QC-01**
  - Given execution is finished,
  - When worker submits for QC,
  - Then the system sets state to `Pending Internal QC`.
- **AC-QC-02**
  - Given job is in `Pending Internal QC`,
  - When internal QC fails,
  - Then the system sets state to `Rework` and requires failure reason code.
- **AC-QC-03**
  - Given job is in `Pending Internal QC`,
  - When internal QC passes,
  - Then the system sets state to `Pending Customer Acceptance`.
- **AC-ACC-01**
  - Given job is in `Pending Customer Acceptance`,
  - When customer rejects outcome,
  - Then the system sets state to `Rework` and captures rejection reason.
- **AC-ACC-02**
  - Given job is in `Pending Customer Acceptance`,
  - When customer accepts outcome,
  - Then the system sets state to `Completed`.
- **AC-REWORK-01**
  - Given a rework iteration is created,
  - When it is saved,
  - Then category must be one of `Free Warranty Rework`, `Paid Scope Expansion`, `Goodwill Rework`.
- **AC-REWORK-02**
  - Given rework cycles reach alert threshold,
  - When threshold count is met,
  - Then system creates escalation alert for manager review.

### 14.6 Worker Responsibility
- **AC-WORKER-01**
  - Given any active job,
  - When assignment is validated,
  - Then exactly one active primary responsible worker exists.
- **AC-WORKER-02**
  - Given a primary worker reassignment request,
  - When reassignment is confirmed,
  - Then system stores old/new assignment with effective timestamp and actor.
- **AC-WORKER-03**
  - Given a supporting worker submits logs,
  - When entries are saved,
  - Then entries are attributable to that worker and do not alter primary ownership.

### 14.7 Material Tracking and Cost Accuracy
- **AC-MAT-01**
  - Given materials are procured,
  - When purchase is recorded,
  - Then system stores purchase event separately from consumption events.
- **AC-MAT-02**
  - Given invoice is generated,
  - When material cost is computed,
  - Then only consumed quantities are billable by default.
- **AC-MAT-03**
  - Given material is purchased but not consumed,
  - When cost rollup runs,
  - Then item is tagged `purchased_not_consumed` and excluded from customer invoice unless explicit approval exists.
- **AC-MAT-04**
  - Given consumed quantity exceeds purchased quantity,
  - When user attempts closure,
  - Then system blocks closure until discrepancy is resolved or manager override is logged.

### 14.8 Payments and Debt Lifecycle
- **AC-PAY-01**
  - Given a job is `Completed`,
  - When payment transaction is recorded,
  - Then transaction is immutable and includes method, amount, actor, and timestamp.
- **AC-PAY-02**
  - Given cumulative paid amount is less than final total,
  - When payment is posted,
  - Then system sets payment status to `Partially Paid` and creates/updates debt record.
- **AC-DEBT-01**
  - Given debt exists with outstanding > 0 and due date not passed,
  - When debt state is evaluated,
  - Then state is `Active`.
- **AC-DEBT-02**
  - Given debt exists with outstanding > 0 and current date > due date,
  - When debt state is evaluated,
  - Then state is `Overdue` and overdue days counter updates.
- **AC-DEBT-03**
  - Given outstanding reaches zero,
  - When debt recalculation runs,
  - Then state is `Settled`.
- **AC-DEBT-04**
  - Given debt write-off action is requested,
  - When actor lacks required role or reason is missing,
  - Then system blocks write-off.
- **AC-DEBT-05**
  - Given debt write-off is approved by authorized manager with reason,
  - When action is submitted,
  - Then state is `Written Off` with audit trail.
- **AC-DEBT-06**
  - Given partial payment is recorded without due date input,
  - When debt record is created,
  - Then default due date is set to 30 days from payment date.
- **AC-DEBT-07**
  - Given debt records exist,
  - When daily scheduler or payment/debt mutation event runs,
  - Then debt states and overdue days are recalculated deterministically.

### 14.9 Priority and Queue Under Load
- **AC-QUEUE-01**
  - Given multiple approved jobs are waiting,
  - When queue order is computed,
  - Then jobs are sorted by priority, then approval timestamp, then creation timestamp.
- **AC-QUEUE-02**
  - Given active + waiting volume exceeds configured capacity,
  - When system enters high-load mode,
  - Then low-priority reschedule recommendation is shown for new low-priority jobs.
- **AC-QUEUE-03**
  - Given an `Emergency` job arrives under high load,
  - When preemption occurs,
  - Then system logs preempted job IDs, reason, actor, and timestamps.

### 14.10 Closure, Auditability, and Permissions
- **AC-CLOSE-01**
  - Given a job is `Completed`,
  - When outstanding debt is `Active` or `Overdue`,
  - Then job is allowed to move to `Closed` if debt record is valid and settlement snapshot is stored.
- **AC-CLOSE-02**
  - Given a job is not `Completed`,
  - When user attempts to set `Closed`,
  - Then system blocks transition.
- **AC-CLOSE-03**
  - Given a job is cancelled after consumption exists,
  - When cancellation is submitted,
  - Then system auto-generates partial settlement summary and requires approver before closure.
- **AC-CLOSE-04**
  - Given a cancelled job has customer prepayment,
  - When closure is attempted without refund-or-credit disposition,
  - Then system blocks closure.
- **AC-CLOSE-05**
  - Given a job is already `Closed`,
  - When a user attempts workflow state transition,
  - Then system denies transition and requires manager-authorized exception process outside normal workflow.
- **AC-AUDIT-01**
  - Given any major action (state change, estimate approval, payment, debt write-off, override),
  - When action succeeds or is blocked,
  - Then audit trail contains actor, action type, before/after values (where applicable), reason/note, and timestamp.
- **AC-AUTH-01**
  - Given a user without permission attempts restricted action,
  - When action is requested,
  - Then system denies action and logs authorization failure.

### 14.11 Reporting and Data Integrity
- **AC-REP-01**
  - Given reporting period is selected,
  - When revenue report is generated,
  - Then totals equal sum of immutable payment ledger entries for that period.
- **AC-REP-02**
  - Given debt aging report is generated,
  - When records are bucketed,
  - Then each debt appears in exactly one aging bucket based on overdue days.
- **AC-DATA-01**
  - Given concurrent worker log submissions,
  - When entries arrive near-simultaneously,
  - Then system stores all entries without loss and orders them by timestamp with deterministic conflict handling.
- **AC-DATA-02**
  - Given estimate revisions can occur concurrently,
  - When customer approval is submitted for non-latest revision,
  - Then system rejects approval and returns latest revision required message.

