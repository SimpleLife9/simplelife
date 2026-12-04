# SimpleLife — Complete Product Phase Roadmap

**Source:** ChatBending Master, Anexo 141 (20 November 2026)  
**Technical baseline:** `45e49c40e2a04d8c06c2c583ff14e6b4d8dfcc13`  
**Status:** roadmap and dependencies prepared; phases are not implemented by this document.

## Delivery sequence

### Phase 0 — Engineering stabilization and phase readiness

This is a preparation phase, not a new product module. It prevents new features from multiplying the current architectural debt.

**Deliverables**
- Baseline and test evidence recorded.
- Incremental extraction plan for the oversized `App.jsx` and E2E test file.
- Domain/service/UI boundaries established gradually, preserving existing behavior.
- Existing task, goal-relation, Inbox, project and Auth validation gates reconciled.
- Real authenticated test identity lifecycle documented before backend E2E.
- Existing Notes/Ideas, Lists and account/preferences lifecycle gaps closed or explicitly deferred.
- Navigation plan aligned with the approved structure: Hoy, Agenda, Inbox, Mi vida, Espacios.

**Exit gate:** current modules can be safely extended; behavior is covered; unresolved validation gates are explicit; no silent backend/security changes.

**Closeout decision (21 Nov 2026):** CLOSED WITH ACCEPTED DEFERRALS, on Robert's explicit instruction. Pending manual checks remain deferred—not PASS—and are itemized in `BUILD_STATUS.md`. Phase 1 Agenda may begin; its first schema migration remains blocked on the open design contracts below.

### Phase 1 — Agenda and time management (Vision Phase A)

**Objective:** make time visible and manageable without confusing tasks with calendar commitments.

**Deliverables**
- Events/commitments as their own domain, separate from tasks.
- Daily, weekly and monthly calendar views.
- Day timeline.
- Event duration, local timezone semantics and all-day events.
- Availability and overlap/conflict detection.
- Configurable protected time blocks (sleep, meals, gym, family, rest).
- Recurring events/tasks and explicit exception handling.
- Event reminders/countdowns within honest platform capabilities.
- Navigation integration as the Agenda destination.

**Exit gate:** users can create, view, edit, cancel and reschedule events; distinguish events from flexible tasks; see conflicts and protected blocks; recurring series and exceptions behave predictably; persistence, ownership and timezone tests pass.

### Phase 2 — Universal Inbox and intelligent capture (Vision Phase B)

**Objective:** capture anything with minimal friction and turn it into traceable, recoverable information.

**Deliverables**
- Text capture with original preservation and lossless multi-item splitting.
- Eight advisory categories: task, event, request, habit, goal/subgoal, project, note/idea and list.
- Confidence/clarification indicators, manual correction and auditable acceptance/rejection.
- Owner-scoped, traceable destinations: task, Agenda Event, existing Goal/Subgoal, Project, note/idea and list.
- Indexed full-text search and paginated navigation across the full capture archive.
- Cross-archive normalized duplicate discovery without automatic merge/deletion.
- Secure processing queue, bounded retries, leases, authenticated worker and scheduled-dispatcher endpoint.
- Recoverable 30-day trash, followed by bounded physical purge and privacy-safe audit metadata.
- Desktop/mobile web flows, local Whisper.cpp voice transcription, encrypted offline persistence and idempotent synchronization.
- First-party statistical Inbox classifier (`inbox-tfidf-hybrid-v1`), trained only on synthetic examples; advisory-only, no external inference provider, no automatic destination creation.

**Dependency:** Agenda event contracts exist and Inbox creates Events through the authenticated Agenda writer. Habit and Request destination workflows remain in their later phases.

**Implementation status — 4 December 2026: IMPLEMENTED IN DEV / INTEGRATION CI PASS / RELEASE NOT CLOSED.**
- Clean-history integration candidate: [PR #101](https://github.com/SimpleLife9/simplelife/pull/101), branch `phase2-clean-integration-20261204`, based directly on `main` at `891db9b11deba03a4142d1731f0d6789f1c013b9`. The integration contains 131 changed paths and the branch is currently 6 commits ahead / 0 behind `main`. The historical source PR #97 remains open for traceability and is not the release candidate.
- Exact-HEAD CI [run #47393473167](https://github.com/SimpleLife9/simplelife/actions/runs/47393473167) completed SUCCESS on `01c6a9ce5fd13b095fdc9ddbf81539f56fdc8dbb`. The subsequent roadmap-only correction at `32f1923f02aa5d8a0e7a2650324bb150b45f1238` has CI [#47394527909](https://github.com/SimpleLife9/simplelife/actions/runs/47394527909); the following owner-acceptance and Inbox-spec documentation commits moved HEAD to `8564e2d8f0814a9a15e30aea7b43f0cd2269341d`, whose exact-HEAD CI [#47395430497](https://github.com/SimpleLife9/simplelife/actions/runs/47395430497) was running at this checkpoint. This roadmap correction also requires a new exact-HEAD CI run. CI coverage includes unit, browser/mobile, ephemeral Postgres/RLS/migration, Deno dependency, local Edge Runtime, production build, PWA cold-start offline and Cloudflare Preview cold-launch after a full browser restart. This is code/CI evidence, not owner acceptance or production certification.
- The first-party bundled classifier `inbox-tfidf-hybrid-v1` uses TF-IDF + multinomial logistic regression, trained only on synthetic Spanish/English examples. It is advisory-only, its score is not a calibrated probability, ambiguity requests clarification, and no destination is created automatically. The deployed DEV worker v2 bundle includes the classifier module and model artifact. Owner-facing correction/rejection acceptance for this exact Preview/DEV build is still open.
- DEV `inbox-processing-worker` v2 and `inbox-processing-process` v2 are ACTIVE with their intended secret-only / JWT authentication modes. The local-transcription migration is applied. The remote STT queue migration remains unapplied and its worker disabled; no external provider or paid inference is used.
- Existing owner records confirm local Whisper.cpp transcription and saving, desktop/Android offline capture/sync, and browser-level Android offline cold reload. No private audio is routed to external inference. Phase 3 ARIA Planner/mission execution is out of Phase 2 scope.

**Open exit gates — Phase 2 is not yet certified closed:**
1. Independent human code review of the 131-file clean integration PR #101. No review submission or review thread is recorded; author self-approval is not a substitute.
2. Hosted authenticated synthetic E2E against the newly deployed DEV worker/process revision. Local Edge Runtime CI and prior scheduler tests do not prove this exact hosted authenticated path.
3. Owner-facing classifier correction/rejection acceptance in Preview/DEV, including confirmation that proposals never create destinations automatically.
4. Physical Android hardware airplane-mode/radio-off cold-start and reconnect/idempotent retry. Browser DevTools offline emulation is not equivalent.
5. Recovery-key rotation acceptance. Recovery-key restore is recorded PASS; rotation remains unverified and the previous key remains valid.
6. Obtain a successful exact-HEAD CI run after the latest documentation changes; do not reuse the older passing SHA as proof for a newer commit.

**Release boundary:** PR #101 remains OPEN / Ready for review pending independent review and owner/device acceptance. No production migration or deployment. No remote transcription provider, billing, ARIA unpause, or private-audio transmission.
### Phase 3 — ARIA intelligent planner (Vision Phase C)

**Objective:** turn tasks, events, availability and user preferences into an explainable daily plan.

**Deliverables**
- Six approved priority criteria: commitments, impact, dependencies, time, context and balance.
- Adaptive Today with one lead action and two next actions.
- Plan proposals and schedule suggestions.
- Accept/edit/reject workflow.
- “Mi día cambió” replanning.
- Protected commitments and explicit Human Gates.
- Optional morning and end-of-day routines.

**Dependency:** requires stable Agenda, task duration/relations and Inbox data. Numerical priority weights remain an open design decision.

### Phase 4 — Habits and training (Vision Phase D)

**Objective:** track consistency and detailed exercise performance without conflating the two.

**Deliverables**
- Habit schedules/frequency, reminders, history, streaks, pauses and exceptions.
- Habit-to-goal relations.
- Separate training sessions/routines/exercises.
- Per-set repetitions, weight, increments and notes.
- Training history, volume and records.

### Phase 5 — Skill Tree and progress dependencies (Vision Phase E)

**Objective:** reveal real prerequisites and routes between goals, projects and decisions.

**Deliverables**
- Dependencies between goals/projects/decisions.
- Prerequisites using goals, metrics, resources, money, time and milestones.
- Skill Tree visualization.
- Clear blocked/unlocked reasons.
- Distinguish hard constraints from “not recommended yet”.
- ARIA suggestions remain proposals until accepted.

### Phase 6 — Statistics and Life Pressure (Vision Phase F)

**Objective:** help review outcomes and respond to repeated postponement with evidence and humane recovery.

**Deliverables**
- Daily/weekly/monthly/yearly statistics.
- Progress, completion, postponement, blocked work and time by life area.
- Weekly review.
- Four configurable states: Normal, Warning, Pressure and Intervention.
- Cause analysis before interventions.
- Reversible, optional, transparent measures and emergency escape.

### Phase 7 — Shared Spaces (Vision Phase G)

**Objective:** coordinate family/work/other groups without sacrificing personal privacy.

**Deliverables**
- Spaces, invitations, members and roles.
- Object/action-level permissions.
- Shared tasks and lists with owners, comments, dates and statuses.
- Requests with accept/reject/counter-propose; a request is not a commitment until accepted.
- Calendar/availability sharing with privacy defaults.
- Audit and revocation.

**Dependency:** requires tested identity/ownership and a granular permission model. Membership alone must not expose private data.

### Phase 8 — ARIA and external-system integrations (Vision Phase H)

**Objective:** bring authorized context from connected systems into planning and review.

**Deliverables**
- Contextual assistant and governed background operations.
- Assistant/copilot/agent autonomy by action scope.
- Initial read-only connections to BattleCruiser and CuevaCoin.
- Metrics with source, unit, period, timestamp and verification state.
- Source systems remain the systems of record.
- External writes require separate authorization and audit.

### Phase 9 — Mobile and operational reliability (Vision Phase I)

**Objective:** make the product resilient across devices and suitable for controlled release.

**Deliverables**
- Encrypted offline data where approved.
- Capture queues, retry, idempotency, conflict handling and recovery.
- Push/reminders/background behavior tested by platform.
- Native app only where PWA capabilities cannot meet required guarantees.
- Export, backup, restore and account deletion.
- Observability, safe logs, rollback, migration recovery and controlled release.

### Phase 10 — Digitalización Vital (Vision Phase J)

**Objective:** make the platform reusable for individuals, families and businesses.

**Deliverables**
- Reusable space templates and workflows.
- Modular integration contracts.
- Customer, packaging, support and commercial model.
- Tenant/privacy/security model for external use.

## Cross-phase backlog (does not replace the phase order)

- Finish the complete Notes/Ideas and Lists maintenance lifecycles.
- Global search.
- Account/profile/preferences and data export/deletion.
- Consistent empty/error/loading states, accessibility and responsive quality.
- Keep the user-approved navigation model consistent.

These items should be attached to the earliest phase whose implementation depends on them, rather than creating standalone parallel work.

## Dependency overview

- Phase 0 → all phases.
- Phase 1 → Phase 2 event classification; Phase 3 planning; Phase 7 shared calendar; Phase 9 calendar sync/offline.
- Phase 2 + Phase 1 → Phase 3.
- Existing goals/projects/tasks → Phase 5.
- Phase 1 + Phase 3 + Phase 4 → stronger Phase 6 measurement.
- Stable ownership/auth + Phase 1 → Phase 7.
- Stable contracts and scopes → Phase 8.
- Reliable sync/data recovery design → Phase 9.
- Stable platform and operating model → Phase 10.

## Rule for complete phases

A phase is delivered as one coherent product capability but may use several small pull requests internally. “Complete phase” does not mean one enormous pull request. It means all parts share one contract, integrate together, pass regression and close with one auditable phase record.
