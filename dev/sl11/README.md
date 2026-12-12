# SL-11 · DEV source receipt protocol

## SL-11 · 2026-12-12 · DEV acceptance of six readings

The owner authorized read-only access in each source. SimpleLife DEV verified and stored six distinct receipts for the same profile. BattleCruiser reported inventory value and estimated sales by period and by closed jornada in CUP. CuevaCoin FORTUNA reported contact payables in CUP, USD and EUR. The checks matched owner, link, unit, scope of the original challenge, period, key identifier, consumption window and quality. Earlier unsuccessful requests produced no duplicate receipts. Estimates cannot complete goals. No commercial values or identifiers are included here.

- Accepted DEV revision 81107d91663e3f1c96f5ae208a611f1023f972a1 in #117. CI 49026973512 and route checks 49026973671 passed. The separate SL-11 branch retains the connector files and excludes the unfinished ARIA work tracked in #115.
- BattleCruiser #549 b88d5fe9b12a350b8228780802c44061513b9bcb deployed by 49039684071. CuevaCoin #80 4e09eef58223b85eb7bda69d1bc40ed2b44b39c8.
- Durable transport was explicitly approved for this single profile. Migrations 20261212180256, 20261212180257 and 20261212180258 pin both source keys, destination, mode and active profile. Migration 20261212212052 selected the accepted DEV origin. A new verified deployment requires an atomic origin and binding change. Per-read consent, challenge expiry, owner isolation and revocation still apply.
- Rollback: disable the destination first, then disable the source connectors. Restore the previously verified client and pin as a pair before reopening. Keep the receipt ledger, revoked links and spent challenges intact. Do not reapply bootstrap SQL to the live databases.
- Separate branch CI, integration, post-merge regression and final manual validation must be recorded in the PR and [Anexo 142](https://app.notion.com/p/41efeb355ec18137a1a0edb81f229554). No production release of SimpleLife or activation of ARIA is included.

## Historical design notes (before deployment)

No source deployment or actual account connection yet. Both source databases currently have only LIVE projects available. CuevaCoin's official login and FORTUNA dispatch explicitly restrict origin to its own application. Do not change CORS or send a CuevaCoin password/JWT to SimpleLife as a workaround. BattleCruiser has authenticated report RPCs but no purpose-bound SimpleLife source grant.

## Proposed handshake

1. A signed-in SimpleLife owner selects a privately owned goal and exact metric/scope/period. The destination server generates a random nonce and opaque binding (never user ID), stores a pending challenge with expiry <=5 min, signs with its DEV key. Source and destination keys must be pinned independently, not supplied by an untrusted browser.
2. In the existing source application's own authenticated origin, the user reviews and approves that exact signed challenge. Source-side code validates its session, owner/resource permissions, read-only scope, purpose and challenge, obtains a fresh complete projection, and issues an Ed25519-signed minimal receipt. No raw business rows, names, transaction descriptions, source JWT or privileged key crosses the application boundary. A manual copy/paste of a receipt, if used in initial DEV, is not a copy/paste of credentials.
3. SimpleLife server verifies source signature, pinned key ID, audience, challenge nonce and binding, exact scope, unit and period, fresh times, scalar and classification. Persist via an atomic transaction that revalidates current consent and owner, consumes nonce and unique receipt ID, and records immutable provenance. Revocation, concurrent redemption and replay must fail; a verified signature alone is NOT enough.
4. Display only trusted receipts and historical/stale distinction. A source estimate never auto-completes a goal. No source write operations. Any live source-side release requires the existing source governance and explicit authorization; do not change those production apps to create a DEV test.

The pure protocol library and generated ephemeral key tests implement cryptographic envelope validation, not source identity, key provisioning, transport, atomic persistence or source release. Do not advertise a live integration yet. The next increment must connect authenticated source handlers to this protocol and persist challenges/receipts in SimpleLife DEV with owner isolation and revocation.

## Concrete deployment candidates
- `destination-edge.ts` validates the SimpleLife user with Auth, uses the service-only DB routines, pinned key IDs and CORS restricted to the exact DEV Preview. The DEV UI is behind an explicit build flag. No keys or source tokens in it.
- `source-edge.ts` authenticates only the source application's own JWT with its publishable key. Source credentials never leave that origin. Both known production project URLs are explicitly blocked; a separate governed release is necessary.
- `battlecruiser-inventory-snapshot.sql` is a proposed source-only, repeatable-read wrapper around canonical inventory RPCs. It must pass a real PostgREST isolation, admin, completeness and concurrent stock-change test before use; no database change was made in BattleCruiser. Source adapter rejects absent snapshot and never combines independently timed reads. Canonical mixed-family undistributed opening is supported without duplicate value. Decimal amounts requiring sub-cent rounding still fail closed until source rounding policy is agreed.
- The exact destination and source adapters, SQL migration promotion, source consent screen, key configuration and real source accounts remain unactivated. There are currently no source Supabase DEV branches. This is not a live connection.

Source-side two-step consent is implemented: inspect verifies the signed request with no business-data read; the source UI controller requires explicit confirmation, rejects changed/expired scopes, clears data on cancel and issues only a signed receipt. Source UI uses its own authenticated Supabase client and never forwards a session to SimpleLife. Deployment in source apps remains gated by actual source environments and key provisioning.
