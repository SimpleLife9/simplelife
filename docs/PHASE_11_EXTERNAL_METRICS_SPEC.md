# SL-11 — External metrics and connected goals

Status: DEV read-only flows accepted. Integration tracked separately. Base b8846da11c49d398fb31ef13eec648fb771f56d7.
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
Re-use SL-06 goal/criterion/indicator concepts; don't duplicate operational truth. Source-side projection code is pure and not itself authorization. No untrusted caller may claim verified receipt status. The source-owned read endpoint must independently validate source identity, explicit scope, purpose, expiration/revocation, currency, complete read and receipt integrity, and bind its result to the authorized SimpleLife profile and criterion. Only minimal scalar evidence and provenance metadata cross the boundary. No broad service credentials or source session tokens in SimpleLife; no private names, debt notes, employee, transaction or product detail in cross-project receipts. Authenticated source requests must remain subject to their own owner/permission rules. No use of Supabase management authorization as end-user consent.
Persist immutable, idempotent receipts with source revision/period and ownership; reuse existing evidence concepts only after verifying provenance cannot be forged from the normal client. Never turn manual evidence into source-verified evidence by changing a label. Source failure/revocation makes the live state unavailable; previous observations remain historical with clear timestamps. Do not create or alter source PROD tables, grants or Edge Functions without separately approved release.
Exact minor-unit arithmetic, strict currency and date validation, distinct scope, source, metric and period matching, freshness <= 24 hours (proposed upper bound, not final business rule). The initial domain comparison refuses unverified receipts and estimates; no automatic goal mutation.

## Gate matrix
1. Product, source, scope, data, permissions, rollback contract reviewed; first projection tests cover incomplete, duplicate, mismatched, unknown and zero results.
2. Source-specific authorization and real scoped receipt mechanism implemented in DEV; source verification for both products, inventory valuation and debt history with least privilege. No separate source DEV projects currently identified; do not use production writes as test fixtures.
3. Owner-isolated SimpleLife links, receipt persistence, revocation, idempotency and correct criteria comparison. Schema/RLS reviewed and transaction rollback tests; actual authenticated DEV smoke with cleanup.
4. UI end-to-end, error/revocation/stale state, mobile/desktop manual flow, regression, exact candidate Preview, merge and post-merge CI. No fake fixtures reported as real.
5. Release dossier and BUILD_STATUS/ChatBending updated only with observed evidence. Production and write scopes require separate approval.
Rollback of first increment: revert code commit; no schema, source or runtime configuration changes. Later rollout rollback: disable connector, revoke capabilities, preserve auditable historical receipts.

## SL-11 · 2026-12-12 · DEV acceptance of six readings

The owner authorized read-only access in each source. SimpleLife DEV verified and stored six distinct receipts for the same profile. BattleCruiser reported inventory value and estimated sales by period and by closed jornada in CUP. CuevaCoin FORTUNA reported contact payables in CUP, USD and EUR. The checks matched owner, link, unit, scope of the original challenge, period, key identifier, consumption window and quality. Earlier unsuccessful requests produced no duplicate receipts. Estimates cannot complete goals. No commercial values or identifiers are included here.

- Accepted DEV revision 81107d91663e3f1c96f5ae208a611f1023f972a1 in #117. CI 49026973512 and route checks 49026973671 passed. The separate SL-11 branch retains the connector files and excludes the unfinished ARIA work tracked in #115.
- BattleCruiser #549 b88d5fe9b12a350b8228780802c44061513b9bcb deployed by 49039684071. CuevaCoin #80 4e09eef58223b85eb7bda69d1bc40ed2b44b39c8.
- Durable transport was explicitly approved for this single profile. Migrations 20261212180256, 20261212180257 and 20261212180258 pin both source keys, destination, mode and active profile. Migration 20261212212052 selected the accepted DEV origin. A new verified deployment requires an atomic origin and binding change. Per-read consent, challenge expiry, owner isolation and revocation still apply.
- Rollback: disable the destination first, then disable the source connectors. Restore the previously verified client and pin as a pair before reopening. Keep the receipt ledger, revoked links and spent challenges intact. Do not reapply bootstrap SQL to the live databases.
- Separate branch CI, integration, post-merge regression and final manual validation must be recorded in the PR and [Anexo 142](https://app.notion.com/p/41efeb355ec18137a1a0edb81f229554). No production release of SimpleLife or activation of ARIA is included.

### Asociación opcional con un indicador

Cada vínculo permite elegir un indicador activo del mismo propietario y moneda. Se guarda únicamente la relación en external_metric_indicator. No se crea una observación ni se cambia una meta. El cliente puede retirar su asociación, incluso si revocó la lectura. La clave primaria impide duplicarla. El control de acceso en Supabase deniega vínculos revocados, indicadores retirados y cambios de propietario o divisa.
En DEV, aplicar dev/sl11/indicator-link.sql después del esquema de vínculos y ejecutar dev/sl11/indicator-link.test.sql con rollback. Para revertir, ocultar el selector y revocar al rol authenticated los permisos sobre la tabla de asociación. Preservar recibos y relaciones.
