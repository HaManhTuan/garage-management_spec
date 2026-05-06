# Local AI Agent Context

## System Summary

Garage Management is a workflow-governed repair operations system with strict estimate versioning, immutable financial ledgers, debt lifecycle automation, and audit-first mutation tracking.

## Primary Context Documents

- PRD: `_bmad-output/planning-artifacts/prd.md`
- ERD: `_bmad-output/planning-artifacts/erd.md`
- Epics and Stories: `_bmad-output/planning-artifacts/epics.md`
- Story-DB Mapping: `_bmad-output/design/story_db_mapping.md`
- Story Mapping Details: `docs/architecture/stories`
- API Spec: `_bmad-output/design/api_spec.md`
- System Overview: `docs/system-overview.md`
- Domain Model: `docs/domain-model.md`
- State Machine: `docs/state-machine.md`
- API Usage Guide: `docs/api-guide.md`
- Development Rules: `docs/development-rules.md`
- Data Integrity Guide: `docs/data-integrity.md`
- Story Implementation Guide: `docs/story-implementation.md`

## AI Execution Instructions

1. NEVER violate workflow state transition rules.
2. NEVER bypass estimate revision and approval integrity checks.
3. NEVER mutate payment transactions in place; use additive adjustments only.
4. ALWAYS enforce debt formula and non-negative outstanding amounts.
5. ALWAYS write audit logs for critical mutations, including blocked/failed attempts.
6. ALWAYS use API/service layer for business mutations; do not perform direct DB updates.
7. ALWAYS preserve history tables/events; do not overwrite past evidence.
8. ALWAYS apply idempotency (`request_id`) and optimistic concurrency checks on mutation logic.

## Non-Negotiable Invariants

- Exactly one active primary worker per job.
- `In Progress` requires approved estimate and active primary worker.
- Approval must target latest estimate revision only.
- `Closed` jobs are immutable for workflow transitions.
- Invoice/debt/settlement behavior must remain financially reconcilable and auditable.
