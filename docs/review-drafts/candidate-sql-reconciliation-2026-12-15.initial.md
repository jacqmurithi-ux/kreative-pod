# Candidate SQL reconciliation — initial blockers

**Date:** 2026-12-15  
**Branch:** `fix/production-baseline-reconciliation`  
**Base:** PR #1 head `434decc34165ceefff450197c2dff795c5145b72`  
**Disposition:** OPEN / INCOMPLETE / RELEASE NO-GO

## Candidate release entrypoint

File: `supabase/review/20261215_kp_marketplace_single_release.candidate.sql`  
Git blob SHA-1: `3091b6fb2b329fd375d130beb0e47f36fbcddafb`

This is a psql include manifest, not a self-contained production migration. It includes 16 component SQL files:

1. `docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql`
2. `docs/review-drafts/kp-marketplace-stage1-onboarding-migration-addendum.review.sql`
3. `supabase/review/20261215_kp_legacy_shop_archive_import.review.sql`
4. `supabase/review/20261214_kp_operations_kernel.review.sql`
5. `supabase/review/20261214_kp_operations_event_guards.review.sql`
6. `supabase/review/20261215_kp_legacy_shop_materializer.review.sql`
7. `supabase/review/20261215_kp_customer_order_history.review.sql`
8. `supabase/review/20261214_kp_reservation_expiry.review.sql`
9. `supabase/review/20261214_kp_production_completion_eligibility.review.sql`
10. `supabase/review/20261214_kp_service_rpc_wrappers.review.sql`
11. `supabase/review/20261214_kp_product_media_storage.review.sql`
12. `supabase/review/20261214_kp_share_attribution.review.sql`
13. `supabase/review/20261214_kp_share_checkout_attribution.review.sql`
14. `supabase/review/20261214_kp_verified_reviews.review.sql`
15. `supabase/review/20261214_kp_product_discovery_metrics.review.sql`
16. `supabase/review/20261215_kp_creator_workspace_read_api.review.sql`

The archive and materializer components are legacy migration work and must not be in the marketplace onboarding release path. Their inclusion is a release packaging defect even before the SQL bodies are validated.

## Confirmed object-level conflicts

### A. Foundation versus deployed marketplace core

File: `docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql`  
Git blob SHA-1: `ef2e8fcd4e2c262c141428b58330cceca6040fe1`

- It declares `public.kp_marketplace_admins`; production authority is `private.kp_marketplace_admins`. Do not create a second authority table. Existing helper `private.kp_is_marketplace_admin()` already targets the private relation.
- It declares `public.kp_variant_inventory` using `CREATE TABLE IF NOT EXISTS`. The live relation exists and is authoritative. IF NOT EXISTS does not compare or reconcile its actual definition.
- It declares `public.kp_products.currency`; production `public.kp_products` has no such column. No currency column should be added by assumption.
- It declares core relations with `CREATE TABLE IF NOT EXISTS`, which can silently accept incompatible live definitions.
- Its product discovery index includes `price_kes` in the key, while the live index `kp_products_discovery_idx` is on `(status, category_id, created_at DESC)`. Index drift must be explicitly reconciled, not hidden by IF NOT EXISTS.
- Its inventory event table is declared in `public`; production event history is in `private.kp_inventory_events`. This is a schema and privilege boundary conflict.
- Existing product/variant composite uniqueness and foreign-key ownership structure must be retained exactly.

### B. Stage 1 addendum

File: `docs/review-drafts/kp-marketplace-stage1-onboarding-migration-addendum.review.sql`  
Git blob SHA-1: `4dfde587cd5d6de4c6f44fe2dbb8023d7a83c2d3`

- It introduces additional order, reservation, outbox, verification and migration-batch objects. These are genuinely new candidates, not proof that the deployed foundation should be recreated.
- It depends on base relations and functions from the foundation. Every dependency must be checked against the deployed catalogue and corrected to existing object names/schema.
- The migration-batch/source-map workstream is for legacy data migration and should be separated from marketplace onboarding.
- No SQL from this addendum has been run against a production-equivalent reconstructed baseline in this session.

### C. Operations kernel and legacy materializer

Files:
- `supabase/review/20261214_kp_operations_kernel.review.sql` (Git blob SHA-1 `279758800c8070cc4168ba38990097956f513563`)
- `supabase/review/20261215_kp_legacy_shop_materializer.review.sql` (Git blob SHA-1 `6397f4b92eec4e44fc747917e42f20bbb4f3ed39`)

- The operations kernel uses variant IDs and `kp_variant_inventory`; preserve this model, but its complete statements, dependencies, policies, and grants still require full reconciliation.
- The legacy materializer is a separate import workstream. It includes protected source details and a typed import function. It must remain isolated from normal marketplace release.
- Its aggregate-stock handling must never silently allocate stock to variants. Candidate code explicitly blocks sale where `legacy_stock_unallocated` is set; this invariant needs dedicated tests.

## Security and fixture findings

- Production marketplace core uses seven existing private SECURITY DEFINER helper/operation functions, all with empty search_path. Candidate changes to these must be compared against exact deployed definitions and function ACLs.
- Existing public marketplace policies rely on `private.kp_is_marketplace_admin()` and `private.kp_is_creator_member(uuid)`. Replacing helper names or moving authorization relations can break or weaken access control.
- The existing fixture `supabase/tests/bootstrap.sql` is a synthetic bootstrap, not a production-equivalent Supabase PG17.11 baseline. Tests against it alone cannot establish safe forward migration behavior.

## Next required work

1. Complete a per-file, per-statement inventory of all 16 include components and every nested dependency.
2. Finish the exact sanitized catalogue export, including constraints, ACLs, sequences, schema grants, role memberships, defaults, dependencies, and all object definitions.
3. Build a production-specific forward-only delta that validates the live foundation and creates only genuinely missing objects.
4. Move legacy archive/import/materializer work into a separately gated migration programme.
5. Reconstruct and test on PostgreSQL 17.11 before any release approval.

## Safety

No production write, migration, merge, deployment, administrator provisioning, or club-shop change was performed. PR #1 remains draft. This report is a static/reconciliation checkpoint, not a release approval.
