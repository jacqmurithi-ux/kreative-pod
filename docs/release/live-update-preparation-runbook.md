# KREATIVE POD live-update preparation runbook

**State: PREPARED FOR REVIEW — NOT CLEARED TO DEPLOY.**

This runbook is deliberately compatible with the owner's constraints:
- No paid Supabase branch or separate staging project.
- No new Supabase test accounts or fake creators/customers.
- No test orders, test payments, stock mutations or replay of historical Paystack events.
- No production migration, Edge Function deployment, Pages deployment, merge or live cutover without separate explicit approval of the exact release action.
- The Timau Union FC club shop, its `club-shop` Edge Function, Paystack webhook, donations, inventory, customer history and existing authentication must remain untouched.

## What the current code expects

- Repository: `jacqmurithi-ux/kreative-pod`.
- Deployment target: GitHub Pages. The current Pages workflow in `.github/workflows/pages.yml` deploys the repository root from `main` on every push to `main`; it is not a feature-branch preview workflow.
- Marketplace browser API: `https://owvvimydkjsjlrmnzvdi.supabase.co/functions/v1/kp-marketplace`.
- Browser authentication: the existing Supabase project and its publishable key, through `creator/supabase-client.js`. No service-role or Paystack secret belongs in browser files.
- Marketplace backend: separate `kp-marketplace` Edge Function and `kp_*` database objects. The existing club-shop function and objects are not to be reused or modified.

## Production readiness findings

1. The production database has not had the KREATIVE POD `kp_*` migration applied. The consolidated SQL is still a candidate, not an applied migration.
2. The current public homepage and account/workspace clients call the `kp-marketplace` endpoint. The endpoint and required production configuration must be verified before a public cutover; do not assume that a function source file in GitHub is deployed.
3. The creator workspace has authenticated, creator-scoped read projections and the guarded production-completion action. The complete dispatch/delivery/returns/refunds/disputes/customer-notification and cross-creator exception state machine is not yet implemented.
4. Payout history and ledger projections exist; payout batch approval, transfer execution, failure handling and reconciliation are not yet an end-to-end operating workflow.
5. Media controls and crawler-ready product share previews are not yet complete.
6. Legacy shop data has not been imported or reconciled against a production snapshot. No legacy payment evidence may be replayed as a new payment.
7. PostgreSQL 16 and 17.11 candidate CI passing is useful SQL evidence, but it does not exercise Supabase Auth, PostgREST, Storage, deployed Edge Function secrets or live Paystack.

## Safe live cutover sequence

### Gate 0 — release evidence
- Freeze the exact release commit and candidate SQL bytes.
- Recompute SHA-256 from the committed SQL file; record its Git blob SHA, commit SHA and CI run IDs.
- Complete the production PostgreSQL security review of the actual schema, grants, RLS, policies, triggers, foreign keys, indexes and SECURITY DEFINER functions. Do not blanket-revoke existing club functions or alter unrelated club controls.
- Confirm a current recoverable database backup and document who can restore it.
- Finish the missing operational workflows and their automated tests.
- Keep this PR open and unmerged while any gate is incomplete.

### Gate 1 — production migration (separate explicit approval required)
- Review the exact final migration against the current production schema and dependencies.
- Apply only the approved namespaced `kp_*` migration once, using the controlled Supabase migration procedure.
- Verify created objects, grants, RLS and function ownership/search paths.
- Do not run a legacy import in the same unreviewed action. First take and reconcile a source snapshot, then separately approve and run the deterministic import.
- Preserve all existing `shop_*` and `club_donations` data and behavior.

### Gate 2 — marketplace Edge Function (separate explicit approval required)
- Deploy only the function named `kp-marketplace`; do not deploy, rename or edit `club-shop`.
- Configure and verify the required server-side values using the Supabase secrets manager: `KP_PAYSTACK_SECRET_KEY`, `KP_TURNSTILE_SECRET_KEY` where Turnstile is enabled, `KP_CALLBACK_URL`, `KP_ALLOWED_ORIGINS`, plus the platform-provided `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY`.
- Never print secrets into logs, commit them, or place them in HTML/JavaScript.
- Verify CORS origins, Auth token validation, RLS-backed reads, storage bucket policies, Paystack signature verification and webhook idempotency.
- Use existing authorized accounts only. Do not create accounts or generate artificial transactions. Any checkout/payment test that would create a charge or alter stock requires a separately approved, controlled test plan; otherwise leave payment activation disabled until a genuine customer transaction can be safely monitored.

### Gate 3 — customer and creator runtime checks
- Confirm anonymous catalogue reads expose only published product/creator fields and no private customer or payment data.
- With existing authorized identities, confirm customer order history is restricted to the authenticated customer and creator workspace data is restricted to active creator membership.
- Confirm fulfilment-only roles cannot read creator earnings or payout data.
- Confirm creator A cannot read or mutate creator B's orders, products, inventory or ledger.
- Confirm expired/invalid sessions fail closed and sign-out clears the session.
- Verify the club shop separately with read-only page/navigation checks; do not submit its checkout or donation form as part of marketplace validation.

### Gate 4 — GitHub Pages website update (separate explicit approval required)
- Confirm the feature branch contains the final, approved site and that all links/assets resolve.
- Review the exact diff to `main`; the Pages workflow deploys the entire repository root, so merging this PR changes the live Pages site.
- Merge only after Gates 0–3 are signed off. The push to `main` triggers the existing Pages workflow.
- Verify the GitHub Pages deployment result and the published homepage, catalogue, product deep links, customer order page, creator sign-in/workspace and support-club link.
- Confirm the club's existing shop URL and donation route still work and their repository/function/data were not modified.
- If a cutover check fails, remove or disable marketplace entry points and restore the previous Pages artifact/commit. Do not drop marketplace financial/audit tables or rewrite ledger history as a rollback.

## Current deployment decision

**Do not merge or deploy yet.** The present candidate is not production-ready because the runtime, operations, payout, media, reconciliation and final production security gates remain open. A GitHub Pages deployment now would publish clients that call a marketplace API whose production schema/function have not been brought live and verified.

The no-paid-branch/no-new-test-account constraint is respected. The remaining checks must use static/automated tests, read-only production inspection, and carefully approved operations against existing identities; they must not invent users or financial activity.
