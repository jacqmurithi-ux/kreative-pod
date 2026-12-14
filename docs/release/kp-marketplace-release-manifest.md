# KREATIVE POD marketplace release manifest

**Status: NOT READY FOR PRODUCTION — candidate only.**

This manifest records the exact consolidated SQL artifact currently under validation. It is not an authorization to apply the migration, import legacy records, merge the pull request or deploy the public site.

## Exact release candidate

- Repository: `jacqmurithi-ux/kreative-pod`
- Branch: `feat/creator-workspace-supabase-foundation`
- Pull request: https://github.com/jacqmurithi-ux/kreative-pod/pull/1
- Artifact: `supabase/review/20261215_kp_marketplace_single_release.candidate.sql`
- Artifact commit: `650cd97633b02164eb0d1471c6b789dc24c6f2e5`
- Git blob SHA: `[current candidate blob SHA verified in repository]`
- SHA-256 (UTF-8 file bytes): `0baf6639c0559a4c0482045cde7a871d878cc8174928c1e2cca61bea2406a630`
- Size: 184,172 bytes; 3,676 lines
- Composition: 16 ordered SQL components, one outer `BEGIN` and one `COMMIT`; component-level transaction wrappers removed.
- The SHA-256 was recomputed from the fetched committed file contents after the latest candidate commit. The candidate was refreshed after a payment-event source-of-truth review; do not use prior digests. The GitHub blob SHA is available from the exact file revision in the repository.

## Validation evidence

- Component-level PostgreSQL workflow run `49410457699`: passed on PostgreSQL 16 and 17.11, including Edge Function type-check, creator workspace read API and creator isolation tests.
- Exact single-candidate workflow run `49410708163`: PostgreSQL 16 single-candidate job passed, including all five SQL test suites; PostgreSQL 17.11 was still running when this manifest was prepared.
- Latest static-site validation run `49410812264`: passed, including JavaScript syntax checks and homepage/customer-account/creator-workspace structure checks.
- Latest full workflow for the then-current branch head: `49410812218` (candidate and component matrices running at manifest preparation).

Passing disposable PostgreSQL tests is not a Supabase platform runtime test and does not prove production grants, Auth, PostgREST, Storage, Edge Function secrets or Paystack configuration.

## Scope and non-impact boundary

The candidate creates and configures namespaced KREATIVE POD `kp_*` objects and explicitly named `private.kp_*` objects. The existing Timau Union FC club-shop tables, `club-shop` Edge Function, Paystack webhook, shop products/orders/payments/stock, donations, existing Auth configuration and existing club site are outside the candidate's intended scope.

No production SQL has been applied. A read-only production schema inspection confirmed that no \`kp_*\` marketplace tables or functions currently exist; the production database contains the existing \`shop_*\` club-shop tables and other club objects. No legacy source records have been imported. No production payment settings or secrets have been changed. No merge or production deployment has occurred.

## Current implementation coverage

- Shared marketplace foundation, creator membership/RLS, checkout/payment/stock/ledger kernel and append-only event guards.
- Typed legacy archive/materialization and reconciliation manifest.
- Customer-safe historical order projection linked only by exact confirmed Auth email.
- Creator workspace RPC derives creator scope from `auth.uid()` and active membership; owners/managers receive financial and performance data, while fulfilment-only members receive their own fulfilment orders without earnings or payout details.
- Creator workspace panels read paid sales, ledger balances, payout allocations, creator sub-orders, fulfilment history, product inventory and discovery metrics.
- Guarded creator production-completion action checks membership, verified payment and active refund/dispute/reconciliation holds before marking a creator order ready.
- Customer order-history UI, central marketplace shell and creator product share links.

## Release blockers before production approval

1. Complete and document the production PostgreSQL 17.11 security review: actual object inventory, foreign keys, indexes, triggers, effective grants, RLS, SECURITY DEFINER owners/search paths and role boundaries. Do not blanket-revoke existing club functions or change unrelated advisors to obtain a green dashboard.
2. Finish the end-to-end Supabase Auth/PostgREST/Storage/Edge Function runtime tests against an isolated staging project with the exact candidate; disposable PostgreSQL does not emulate those services.
3. Complete the operations state machine for dispatch, delivery/collection confirmation and evidence, failed delivery, returns, cancellations, refunds, disputes, reconciliation holds, customer notifications and cross-creator exceptions. Production completion is the only creator state-changing action currently wired.
4. Implement and test payout batch creation, cutoff policy, approvals, transfer recording and reconciliation. The ledger is not escrow and no automated split settlement is claimed.
5. Complete media safety controls (dimension limits, EXIF stripping, derivatives, malware/moderation workflow) and product-specific social crawler metadata/previews.
6. Rehearse legacy source snapshot extraction, exact order/line/payment/stock reconciliation and idempotent import on a production-like copy. No real import has run; historical Paystack evidence must never be replayed as new sales.
7. Complete backup/restore, rollback and cutover rehearsal, including confirmation that the existing club shop remains functional and unchanged.
8. Re-run all CI against the final branch head and record the final candidate SHA-256, commit SHA, run IDs and test evidence in this manifest.
9. Obtain explicit approval of this exact artifact and release action before any production SQL or Pages cutover.

## Rollback and cutover posture

Before approval, rollback is simply to keep the candidate unapplied and the feature branch unpublished. If an approved migration is later applied, disable marketplace entry points and preserve all `kp_*` audit, payment, ledger and imported records; do not drop or rewrite financial history as a rollback shortcut. Any post-launch schema correction must be a forward, reviewed migration. Re-enable marketplace entry points only after post-deployment verification. The club-shop code and data must remain untouched throughout.
