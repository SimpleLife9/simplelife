# SL-08 — Espacios compartidos y permisos

Baseline: main `8e6a090ecfbc50ff3629f672a7a8f603d6ef67a5` (SL-07 merge). DEV only. Status: DESIGNED; implementation and certification pending.

## Product contract

Private personal records remain owner-only. This phase adds separate family, work, and other shared spaces; memberships and invitations; shared tasks, lists, list items, and comments; requests with accept/reject/counterproposal; and accepted commitments. Sharing never copies or changes a private task, list, calendar event, or other personal record.

### Journeys

1. An owner creates a space. It starts private, with only the creator as owner.
2. An owner/admin invites an email address with viewer/member access. Invitations are visible only to the inviter's space administrators and to an authenticated account whose verified JWT email matches the invitation. Acceptance is explicit and repeat-safe; no contact directory or email delivery is implied.
3. Active members view shared space content. Owner/admin manage space and membership. Editors create/update shared tasks/lists/items and comment. Members can comment, complete assigned shared work, and respond to requests. Viewers read only.
4. A request remains a proposal until accepted. Accept creates one commitment linked to the request in one transaction. Reject/counterproposal never creates a commitment. Repeating an accept is idempotent.
5. Shared availability reveals only busy occupancy when configured; private calendar details are never copied or exposed by this phase.

## Proposed defaults (explicitly resolving open design decisions)

- Roles: `owner` (one immutable owner), `admin`, `editor`, `member`, `viewer`. Owner/admin manage settings and invitations; editor manages shared work; member reads, comments, completes assigned work and responds to requests; viewer reads. There is no implicit access from family/work labels.
- Every space and invitation starts private. Invitation roles default to `member`; callers may choose `viewer`. Promotion to admin requires owner/admin action. Only the owner may transfer ownership; ownership transfer is out of this implementation slice and remains OPEN.
- Per-object/action ACL entries may grant or deny `view`, `edit`, `assign`, `comment`, `respond`, or `administer`; explicit deny wins over role defaults. Membership revocation takes effect on the next database statement. No cached access token extends membership.
- Request states: `requested -> accepted | rejected | counterproposed`; a counterproposal creates a new version on the same request and stays unconfirmed until the recipient accepts. Only the recipient can respond. Expiration/reminders are not yet supported.
- Request context and commitments are visible only to the requester, recipient, or a member explicitly granted object-level view. Active membership by itself does not expose another pair's coordination details.
- Local schedule input includes an IANA zone and is normalized to `timestamptz`. Shared commitments are stored once and are not duplicated into personal `calendar_event` rows in this phase. Availability/calendar projection is deferred until privacy controls and calendar integration are certified.
- No outbound email, push, ARIA, third-party integration, or production deployment is claimed.

## Data and security contract

- Add separate `shared_*` / `space_*` tables; leave owner-private `task`, `user_list`, `list_item`, `calendar_event`, profile, and Inbox RLS unchanged.
- All public tables have RLS enabled. No `anon` access. Authenticated reads/writes are bounded by active membership and action authorization. Invitations are scoped to inviter-admins or the matching authenticated email. Never enumerate emails or profiles.
- State-changing privileged operations use narrowly scoped `SECURITY DEFINER` RPCs with fixed `search_path`, `auth.uid()`/JWT identity checks, least-privilege grants, and row locking where transitions must be atomic. Revoke function execution from PUBLIC and anon.
- Server-side actor and creator identities are derived from the session, not caller-provided user IDs. Composite foreign keys keep objects and assignees inside the same space. Revocation prevents subsequent reads and writes.
- A unique constraint on `space_commitment.request_id` and an atomic accept RPC prevent duplicate commitments under retry/concurrency.

## UX and integration

Add a bounded Espacios entry and page with create/list space, invitation inbox, member roles, shared tasks/lists, comments, and request response. Use existing auth/profile, Supabase client, app shell, and React/Vite conventions. Preserve keyboard labels, error states, responsive layout, and explicit confirmation for accept/reject. No changes to personal pages' source-of-truth behavior.

## Verification matrix

- SQL transactional tests with two authenticated identities: default privacy; shared read; viewer write denial; editor/member allowed operations; non-member denial; invite email isolation; revocation; object-level deny precedence; request transition authorization; accepted commitment uniqueness; counterproposal does not commit; rollback leaves no fixtures.
- Unit/domain tests for roles, ACL precedence, invitation/request transitions, timezone parsing, and idempotency.
- Browser E2E with deterministic Supabase mocks for owner create/invite, recipient accept, member collaboration, viewer denial, request response, empty/loading/error states, and mobile layout.
- Full CI at exact PR SHA; hosted DEV migration ledger, RLS/grants and transaction-safe SQL proof; post-merge CI and verification. Manual Robert validation is separately recorded and is not inferred from CI.

## Dependencies and rollback

Baseline is SL-07 main and Supabase DEV migration `20261210022730`. Existing calendar and task schemas are owner-private. The new domain must not alter their policies. Rollback is additive: disable the new navigation/API and, if all shared records are disposable/confirmed recoverable, remove new tables/functions in a separately reviewed DEV rollback; do not drop real shared content automatically. No PROD migration or deployment.

## Acceptance

Close only after the implemented journeys, exact CI, hosted DEV isolation/idempotency, merge, post-merge CI, Notion Anexo 142 status and evidence readback are complete. Until then status remains OPEN/IMPLEMENTED as appropriate.

## CI and Preview checkpoint — 2026-12-10 UTC

PR #109 was opened after its initial branch push. CI #1153 passed unit and browser suites and applied this migration in ephemeral Postgres; its added SQL assertion harness initially failed because `psql` variables are not interpolated inside a `DO` block. Candidate `034228e` fixes that harness and CI #1154 is validating it. The exact-head Cloudflare Preview check is still waiting for a bot deployment comment. Record a fresh branch commit after PR creation to trigger a new Worker Preview build; the next CI must still compare the deployed commit and every required asset with its own exact build. A stale preview, skipped gate, or production deploy is not acceptable evidence.
