# SL-11 — External metrics and connected goals

Status: first implementation candidate; NOT a certified live connector. Base b8846da11c49d398fb31ef13eec648fb771f56d7.
Authority: Anexo 142 / master specification §3. Sources own their operational data. SimpleLife owns goal links, observations and consent records.

## Product and UX
- Read-only connection first: BattleCruiser sales by closed jornada and inventory value; CuevaCoin FORTUNA payable balance by contact/currency. Connect explicitly, select scope and period, display source, unit, observation date, coverage and verification separately, link to a privately owned goal/criterion, revoke, and show unavailable/stale distinctly from zero.
- The first code increment projects source reports and evaluates candidate goal comparisons. No frontend fetch or fake connected state, no write to either source, no new package or installation.
- Source-reported liquidation sales are estimates, even when their frozen snapshot is authentic. They are not verified cash receipts. No automatic achievement from estimates.
- Inventory uses current operational valuation, not physical final count; select one warehouse and exclude mixed-family duplicate ordinary rows. No partial/cache fallback. Source currency must be confirmed independently. Missing cost is unavailable; validate completeness at the authorized source boundary.
- Debt is the gross payable total for the selected contact and currency, never net of receivables. FORTUNA's open-obligation API does not prove that one specific obligation was settled; that requires an explicit ledger/history proof. Do not infer a debt's identity by name. Empty open list is zero only when the source authorized the exact contact and filters.

## Source contract and actual discovery
Read-only metadata inspection on 11 December 2026: BattleCruiser and CuevaCoin projects are healthy. BattleCruiser `bc_reportes_jornadas_cerradas(date,date,uuid)` (canonical closed settlement snapshots, admin/report permission); `inventario_enriquecido(uuid)` and `inventario_mixto_enriquecido(uuid)` are authenticated, not anonymous. The inventory UI in public/js/m53-inventario-centro.js excludes parent/variant duplicate ordinary rows. The final physical count RPC is not inventory value. CuevaCoin `api.list_obligations(uuid,text,text)` checks contact ownership in the authenticated financial book, supports direction payable and CUP/USD/EUR (minor scale 2). Returns open obligations only. No actual private rows were requested during discovery.
Source repos: https://github.com/Robvg9/battlecruiser and https://github.com/Robvg9/CuevaCoin.

## Domain/data/security
Re-use SL-06 goal/criterion/indicator concepts; don't duplicate operational truth. Source-side projection code is pure and not itself authorization. No untrusted caller may claim verified receipt status. A future source-owned read endpoint must independently validate source identity, explicit scope, purpose, expiration/revocation, currency, complete read and receipt integrity, and bind its result to the authorized SimpleLife profile and criterion. Only minimal scalar evidence and provenance metadata cross the boundary. No broad service credentials or source session tokens in SimpleLife; no private names, debt notes, employee, transaction or product detail in cross-project receipts. Authenticated source requests must remain subject to their own owner/permission rules. No use of Supabase management authorization as end-user consent.
Persist immutable, idempotent receipts with source revision/period and ownership; reuse existing evidence concepts only after verifying provenance cannot be forged from the normal client. Never turn manual evidence into source-verified evidence by changing a label. Source failure/revocation makes the live state unavailable; previous observations remain historical with clear timestamps. Do not create or alter source PROD tables, grants or Edge Functions without separately approved release.
Exact minor-unit arithmetic, strict currency and date validation, distinct scope, source, metric and period matching, freshness <= 24 hours (proposed upper bound, not final business rule). The initial domain comparison refuses unverified receipts and estimates; no automatic goal mutation.

## Gate matrix
1. Product, source, scope, data, permissions, rollback contract reviewed; first projection tests cover incomplete, duplicate, mismatched, unknown and zero results.
2. Source-specific authorization and real scoped receipt mechanism implemented in DEV; source verification for both products, inventory valuation and debt history with least privilege. No separate source DEV projects currently identified; do not use production writes as test fixtures.
3. Owner-isolated SimpleLife links, receipt persistence, revocation, idempotency and correct criteria comparison. Schema/RLS reviewed and transaction rollback tests; actual authenticated DEV smoke with cleanup.
4. UI end-to-end, error/revocation/stale state, mobile/desktop manual flow, regression, exact candidate Preview, merge and post-merge CI. No fake fixtures reported as real.
5. Release dossier and BUILD_STATUS/ChatBending updated only with observed evidence. Production and write scopes require separate approval.
Rollback of first increment: revert code commit; no schema, source or runtime configuration changes. Later rollout rollback: disable connector, revoke capabilities, preserve auditable historical receipts.

## DEV evidence · 2026-12-12

One CUP inventory receipt and one CUP FORTUNA payable receipt persisted under the accepted preview. Both matched owner, link, unit and period and had consumed challenges before expiry. Keep this historical evidence when configuration expires. New history queries select owner and link before applying the 50-row cap. A failed history request does not disable revocation. Time labels describe observation age, never continued authorization. Period sales, individual jornada and additional currencies require separate live evidence. No permanent deployment authorization inferred from temporary access.
