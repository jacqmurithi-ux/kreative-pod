# KREATIVE POD marketplace release manifest

**Status: NOT READY FOR PRODUCTION — live-update package prepared for review; candidate only.**

This manifest records the exact consolidated SQL artifact currently under validation. It is not an authorization to apply the migration, import legacy records, merge the pull request or deploy the public site.

## Exact release candidate

- Repository: `jacqmurithi-ux/kreative-pod`
- Branch: `feat/creator-workspace-supabase-foundation`
- Pull request: https://github.com/jacqmurithi-ux/kreative-pod/pull/1
- Artifact: `supabase/review/20261215_kp_marketplace_single_release.candidate.sql`
- Artifact commit: `650cd97633b02164eb0d1471c6b789dc24c6f2e5`
- Git blob SHA: `2c1e5b4855e4e30e97737088979b29bbc36dba03`
- SHA-256 (UTF-8 file bytes): `ced272b7bb7a3181a4979b4dc3a4ae392023eca8a8361de7ac346bf0f07a606f`
- Size: 184,172 bytes; 3,676 lines
- Composition: 16 ordered SQL components, one outer `BEGIN` and one `COMMIT`; component-level transaction wrappers removed.
- The SHA-256 was recomputed from the fetched committed file contents after the latest candidate commit. The candidate was refreshed after a payment-event source-of-truth review; do not use prior digests. The GitHub blob SHA identifies the exact committed file revision.

## Validation evidence

- Final exact-candidate workflow run `49411509043`: all four jobs passed. Both PostgreSQL 16 and 17.11 exact-candidate jobs successfully applied this exact candidate and passed legacy archive, typed materialization/reconciliation, customer order history, creator workspace isolation/projections, and checkout/payment idempotency tests.
- The same run's component-kernel jobs passed on PostgreSQL 16 and 17.11, including the marketplace Edge Function Deno type-check.
- Static-site validation run `49411392812`: passed, including JavaScript syntax and static page checks.
- Final branch head at manifest update: `870b0ab19bbd3dbe57f8ebf9c7b6585009b14364`. The pull request remains open, draft and unmerged. The live-update preparation runbook is `docs/release/live-update-preparation-runbook.md` (commit `4bf63b2f89f6e04f504e8452195a515ec267c964`).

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
2. Finish end-to-end Supabase Auth/PostgREST/Storage/Edge Function runtime tests against an isolated Supabase staging branch or project with the exact candidate. The linked Supabase project currently exposes only its production `main` branch; no staging branch/project has been created, and no staging runtime test has been claimed. The owner has explicitly ruled out paid Supabase branches/projects and new test accounts. Runtime validation must respect those constraints; no staging branch/project or test account will be created. Disposable PostgreSQL does not emulate those services.
3. Complete and test the operations state machine for dispatch, customer delivery/collection confirmation and evidence, failed delivery, returns, cancellations, refunds, disputes, reconciliation holds, customer notifications and cross-creator exceptions. Production completion is the only creator fulfilment state-changing action currently wired in the marketplace Edge Function.
4. Implement and test payout batch creation, cutoff policy, approval separation, transfer recording, failure handling and reconciliation. Payout tables and creator history projections exist, but an end-to-end payout operations workflow is not yet implemented. The ledger is not escrow and no automated split settlement is claimed.
5. Complete media safety controls (dimension limits, EXIF stripping, derivatives, malware/moderation workflow) and product-specific social crawler metadata/previews. Current media upload checks file signatures but does not complete these controls.
6. Rehearse legacy source snapshot extraction, exact order/line/payment/stock reconciliation and idempotent import on a production-like copy. No real import has run; historical Paystack evidence must never be replayed as new sales.
7. Complete backup/restore, rollback and cutover rehearsal, including confirmation that the existing club shop remains functional and unchanged.
8. Re-run all CI after the remaining operations and UI/runtime work; record the final candidate SHA-256, commit SHA, run IDs and test evidence in this manifest. Current PostgreSQL candidate and component tests pass, but they do not close the runtime or operations blockers.
9. Obtain explicit approval of this exact artifact and release action before any production SQL, Edge Function deployment, merge or Pages cutover. The owner's instruction to prepare a live update is not authorization to execute an unverified migration or publish an incomplete marketplace.

## Live update preparation

The exact Pages behavior and gated cutover sequence are documented in `docs/release/live-update-preparation-runbook.md`. The existing Pages workflow deploys the repository root from `main`; merging this pull request would therefore publish the feature-branch website, not a preview. Do not merge while the marketplace database schema and Edge Function are not deployed and verified. No paid Supabase branch or new test account is to be created.

## Rollback and cutover posture

Before approval, rollback is simply to keep the candidate unapplied and the feature branch unpublished. If an approved migration is later applied, disable marketplace entry points and preserve all `kp_*` audit, payment, ledger and imported records; do not drop or rewrite financial history as a rollback shortcut. Any post-launch schema correction must be a forward, reviewed migration. Re-enable marketplace entry points only after post-deployment verification. The club-shop code and data must remain untouched throughout.


## Production-safe verification snapshot — 15 December 2026

Read-only inspection against the linked production Supabase project is recorded in `docs/release/production-safe-verification-20261215.md` (commit `c97e629e016ca5dea75ab4f5f6977bc4e0bf6a13`).

- Project status: ACTIVE_HEALTHY, PostgreSQL 17.11.
- Production migration history has no KREATIVE POD marketplace migration.
- Production has no `kp_*` marketplace tables.
- Deployed Edge Functions: `club-shop` v18 and `expire-homepage-hero` v1; no `kp-marketplace` function.
- Supabase has only its production `main` branch. No staging branch or new account was created.
- Existing `private.shop_checkout_rate_limits` has RLS disabled according to the Supabase advisor. A read-only direct-grant check returned only `postgres` table grants, not direct `anon` or `authenticated` grants. This does not resolve the advisor or prove all effective access paths. No RLS change was made because it could break the existing checkout rate limiter; a separate policy and privilege review is required.
- Existing SECURITY DEFINER advisor findings (5 anon-executable and 94 authenticated-executable) and disabled leaked-password protection remain existing project findings. No blanket revokes or Auth changes were made.
- Delivery/collection, dispatch, return, refund/dispute, reconciliation operator workflows, customer notifications and full payout operations remain incomplete.
- No live payment, stock mutation, import, deployment or website cutover was performed.

**Current decision remains NO-GO.** The existing PostgreSQL 16/17.11 CI results validate the disposable database candidate only. They do not constitute Supabase Auth/PostgREST/Storage/Edge Function or Paystack runtime verification. The owner’s no-paid-branch/no-new-test-account constraint is respected; do not claim those platform runtime tests passed.


## Subsequent branch-head verification — 15 December 2026

The candidate artifact remains byte-identical to the release-candidate blob recorded above (Git blob `2c1e5b4855e4e30e97737088979b29bbc36dba03`). The branch advanced after the earlier manifest snapshot; the following checks were run against branch head `3c077373162395fe2705d9f25c85f2d87d782a24`:

- Database workflow [49414479591](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49414479591): all four jobs passed, including component tests and application of the exact single release candidate on disposable PostgreSQL 16 and 17.11. The Deno type-check passed in both component jobs.
- Static site workflow [49414479637](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49414479637): passed JavaScript syntax checks and homepage/anchor structure validation.
- PR #1 remains open, draft and unmerged. The GitHub Pages production branch remains unchanged by this verification.

These newer checks supersede the earlier CI run references for the same candidate/branch validation only. They do not close any operational, production security, Auth/PostgREST/Storage runtime, Paystack runtime, migration rehearsal, import, rollback or cutover blockers listed above. The release decision remains **NO-GO**.
