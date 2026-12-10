# SL-04 — Habits, health and training
Baseline: SL-03 closed, main e2f912d3958a0d459efa4c95b4ac3f8717eb1ea5. Sources: Notion master Anexo 1 gym, Anexo 40, 42, 44, 51–58, 142.
## Design
Independent habit identity, planned weekdays (ISO Monday=1), explicit outcome done/partial/missed/exception/not scheduled, no automatic failure from missing data. Optional quantity/duration, time, reminder preference, difficulty, area, goals. Store historical definitions and correction revisions. Initial implementation one daily observation per habit, corrected by append only; this is a provisional granularity, not a replacement for training sessions. No task duplicates or automatic goal completion.
Training: exercise catalog, reusable routine, muscle groups, sessions, exercise instances, ordered sets, reps and load per set, notes, explicit unit normalization, record actual changes; bodyweight/unknown load not treated as zero external load; history and volume/records comparable only for matching units and exercise. Link gym habit evidence without generating duplicate attendance records. No diagnosis or prescription.
Privacy: RLS on all tables, minimum grants, no anonymous access, no external health integration, no production change. No private data in plaintext offline storage. Notifications delivery belongs to SL-09. User choice for inference and protected time.
## First slice
Habit CRUD lifecycle (retire, never delete history), snapshots and corrected daily observations, 7/30 day factual counts and streaks, navigation, SQL and domain tests. DEV migration 20261209222222 tested transactionally before applying. Pending exact CI and browser tests, goal relations, Today/Agenda integration, pattern feedback, full training module and final acceptance. Status OPEN.

## Second slice
DEV migration 20261209222547: six private workout tables, exercise snapshots, reusable routines, actual sessions, set revisions and explicit completion/cancellation. First training UI and exercise history with kg/lb normalization, separate unknown/bodyweight sets. SQL transaction tested before apply. Pending routine lifecycle/atomic reuse, historical correction policy after finalization, complete habit/goal/Today integration, paginated history and browser acceptance. Status OPEN.

## Third slice
Habit links to multiple goals, Today and Agenda advisory panel, direct habit record navigation, atomic server routine reuse. Migration 20261209223556 tested in DEV. Next: browser tests for new flows, search, pattern suggestions, pagination, accurate metrics, training lifecycle and exact CI. Prior CI 48420405950 passed 65 steps. Status OPEN.

## Advanced slice
CI 48430192773: 67 successful steps. Explicit habit feedback, private paginated history (500 rows/page, max 20,000), routine order and lifecycle, unified search, conservative Spanish habit text/local voice capture (editable draft only), adjacent set load changes and comparisons across completed sessions. Non-measured loads break comparability; volume is kg × repetitions. No remote provider. Pending full new CI and explicit session attendance reconciliation.

## Attendance reconciliation
DEV migration 20261209235958: explicit completed-session attendance confirmation RPC, checks RLS and existing daily observation, creates revision 1 only when absent, preserves partial/missed/exception and corrections. Transaction test covers replay, no overwrite, cross-owner denial. Session-to-habit foreign key is the source of association. No automatic attendance or goal completion. Status: pending final exact CI, merge and post-merge confirmation.
