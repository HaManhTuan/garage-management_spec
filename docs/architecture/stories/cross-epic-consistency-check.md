# Cross-Epic Consistency Check (Epic 1-6)

## Scope
- Checked files:
  - `docs/architecture/stories/1-story-data-mapping.md`
  - `docs/architecture/stories/2-story-data-mapping.md`
  - `docs/architecture/stories/3-story-data-mapping.md`
  - `docs/architecture/stories/4-story-data-mapping.md`
  - `docs/architecture/stories/5-story-data-mapping.md`
  - `docs/architecture/stories/6-story-data-mapping.md`
- Canonical source:
  - `_bmad-output/design/story_db_mapping.md`
- Source alignment baseline:
  - PRD business rules and acceptance criteria
  - ERD entities, constraints, triggers, and enums

## Normalization Standard Applied

### 1) Canonical State Names
- Enforced canonical workflow naming in all references:
  - `Created`, `Estimated`, `Approved`, `In Progress`, `Pending Internal QC`,
    `Pending Customer Acceptance`, `Rework`, `Completed`, `Closed`, `On Hold`, `Cancelled`.
- Rule: all state names must be backticked when used as state machine values.

### 2) Canonical Rule/AC Reference Style
- Rule references normalized to explicit PRD labels:
  - `BR <number>` (including sub-rules, e.g., `BR 6.1`, `BR 9.1`, `BR 24.1`)
  - `AC-<DOMAIN>-<NN>` for acceptance criteria.
- Cross-epic rule links were validated for semantic consistency (no contradictory interpretation).

### 3) Canonical Database Object Naming
- Table/column/enum naming aligned to ERD identifiers exactly:
  - Examples: `job_worker_assignments`, `estimate_approvals`, `payment_transactions`, `debt_events`, `audit_logs`.
- Rule: no alias naming in requirement statements when exact ERD object exists.

### 4) Enforcement-Layer Clarity
- Each story keeps explicit separation between:
  - DB-enforced controls (PK/FK/UNIQUE/CHECK/trigger/index constraints),
  - Service-layer controls (authorization policy, aggregate validations, orchestration, scheduler logic).
- Rule: no vague "handled in backend" statements without enforcement reason.

## Cross-Epic Consistency Results

### A. Terminology Consistency
- Status: **PASS**
- Findings:
  - Workflow and financial integrity terms are used consistently across Epic 1-6.
  - Separation of purchased vs consumed materials remains consistent from Epic 3 through Epic 5/6 reporting dependencies.

### B. Rule Reference Consistency
- Status: **PASS**
- Findings:
  - Epic-to-epic rule chaining is coherent:
    - Epic 1 state machine and immutability constraints are respected by Epic 2-6 operations.
    - Epic 2 estimate approval integrity is consistently treated as prerequisite for execution and change governance.
    - Epic 5 ledger/debt integrity is consistently used as the basis for Epic 6 financial reporting.
  - New stories from canonical mapping are now aligned in story docs:
    - Epic 1: `Story 1.6`
    - Epic 4: `Story 4.5`
    - Epic 6: `Story 6.6`, `Story 6.7`

### C. Constraint vs Operation Consistency
- Status: **PASS with explicit service-layer boundaries**
- Findings:
  - Trigger-enforced constraints are consistently referenced where relevant:
    - state transitions,
    - latest-estimate approval integrity,
    - payment immutability,
    - debt formula integrity.
  - Non-native aggregate controls are consistently marked as service-layer transaction logic (for example, material discrepancy aggregate checks).

### D. Audit Observability Consistency
- Status: **PASS**
- Findings:
  - All epics consistently include audit requirements for success/block/failure outcomes.
  - Actor, reason, and before/after traceability expectations are aligned with `audit_logs` design.

## Final Consistency Verdict
- **Cross-epic mapping set is normalized and consistent for Epic 1-6.**
- **No structural contradiction detected** between story mappings, PRD rules, and ERD constraints.
- Remaining non-DB-enforceable items are explicitly and consistently identified as service/scheduler/process controls.

## Recommended Ongoing Guardrail
- Keep this validation checklist for future edits:
  1) Verify any new story references canonical state names and exact ERD object names.
  2) Verify each BR/AC reference maps to at least one concrete DB operation/constraint.
  3) Verify transaction boundary + concurrency section is present and non-generic.
  4) Verify audit requirements include blocked attempts for restricted/invalid operations.
