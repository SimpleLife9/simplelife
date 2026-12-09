# SL-03 — Planner and daily cycle
Baseline: 322534606825d4a343e609df6dbee38810e04a6d. Scope: DEV only; SL-02 closed with hosted HTTPS certification deferred to release. Sources: master annexes 7–19, 34–44, 45–50 and 51–58; roadmap Anexo 142.
## Contracts
- Product/UX: Today shows one proposed focus and two next actions, concise reasons and optional details. Starting, changing, rejecting or resting is an explicit user decision. Free text and voice context, optional quick controls; no mandatory daily questionnaire. Execution distinguishes complete, partial, blocked, cancelled; pause/resume and daily summary must preserve evidence. No automatic changes to commitments or protected time.
- Domain: Task status and calendar reservation status are distinct. A proposal is not a reservation or a task mutation. No blocked, archived, deleted, cancelled or completed task in actionable focus. Confirmed relationships only. Unknown data stays unknown; no invented dependency/energy/balance evidence. No fixed numerical weights approved. Initial provisional ordering is declared task priority, active goal relation, due date, stable ID; not a final priority algorithm. Declared capacity is a filter, not actual free calendar time.
- Data/security: existing owner-scoped RLS reads; no external provider, secret, production mutation or grant expansion. Future persistence must have versioned owner-scoped schema, idempotency, audit and concurrency tests. Calendar writes must use existing Agenda conflict-aware authenticated writers, with complete recurrence/protected-time snapshot. Do not store private plan content in unencrypted browser storage.
- Integration: preserve existing Today, Inbox, Agenda and Mi vida flows; reuse confirmed task relationships and existing scheduling service. External ARIA, notification guarantees, shared spaces and full dependency graph remain separate phases. Do not infer actual availability from due dates.
## Verification matrix
| Requirement | First slice | Exit evidence still required |
|---|---|---|
| Mi vida base reconciliation | inventory existing pages/schema | area, goals/subgoals, projects/milestones, tasks, notes/lists, search, preferences/navigation lifecycle audit |
| Six criteria, Today 1+2, explanation | read-only shortlist and evidence | real Agenda availability/commitments, dependency/context/balance inputs, calibrated ordering, tests |
| Plan acceptance/edit/reject | not implemented | persisted versioned plan lifecycle and conflict-safe Agenda proposals |
| Execution/result/transition | existing complete task flow preserved | pause/resume, partial/block/cancel outcomes, next action/rest, durable evidence |
| Mi día cambió | declared minutes only, ephemeral | free text/voice, interpretation, clarification, reversible replan |
| Daily close and learning | not implemented | summary, user preferences, confirmed patterns, persistence and exception tests |
| Verification/release | unit candidate tests | browser E2E, full CI, persistence and isolation, exact merge evidence |
## Rollback
First slice is read-only; revert its commit to restore original Today. No schema or DEV writes in this slice. Subsequent migrations require separate reviewed data and rollback contract.
Status: OPEN — initial implementation, not phase acceptance.
