# KREATIVE POD — production catalogue capture (interim)

**Capture date:** 2026-12-15  
**Project:** Supabase `owvvimydkjsjlrmnzvdi`  
**Database:** PostgreSQL 17.11 (project metadata previously reported 17.11.0.003, ACTIVE_HEALTHY)  
**Scope:** Read-only catalogue queries. No production DDL/DML was executed.  
**Status:** INTERIM / INCOMPLETE — this is not a complete schema dump and is not sufficient for release approval.

## Existing marketplace relations

Public relations:
- `public.kp_categories`
- `public.kp_creator_applications`
- `public.kp_creator_members`
- `public.kp_creators`
- `public.kp_products`
- `public.kp_product_variants`
- `public.kp_variant_inventory`

Private relations:
- `private.kp_marketplace_admins`
- `private.kp_creator_application_notes`
- `private.kp_marketplace_audit`
- `private.kp_inventory_events`

Previously verified: all 11 relations have RLS enabled; none has FORCE ROW LEVEL SECURITY. Relation owner is `postgres`.

## Confirmed structural facts

- `private.kp_marketplace_admins` columns: `user_id uuid NOT NULL`, `role text NOT NULL`, `active boolean NOT NULL DEFAULT true`, `created_at timestamptz NOT NULL DEFAULT now()`, `created_by uuid NULL`. Primary key is `user_id`.
- `private.kp_is_marketplace_admin()` reads `private.kp_marketplace_admins` and requires `active`.
- `public.kp_variant_inventory` uses `variant_id` as its primary key and foreign key to `public.kp_product_variants(id)` with `ON DELETE RESTRICT`. Checks enforce `quantity_on_hand >= 0` and `0 <= quantity_reserved <= quantity_on_hand`.
- `public.kp_products` has no `currency` column in the live catalogue.
- The existing trigger `kp_variant_inventory_initialize` runs AFTER INSERT on `public.kp_product_variants` and invokes `private.kp_initialize_variant_inventory()`.
- Existing variant indexes include:
  - `kp_variant_combination_unique`: unique on `(product_id, COALESCE(lower(btrim(size_label)), ''), COALESCE(lower(btrim(color_label)), ''), attributes)`.
  - `kp_variant_sku_unique`: unique on `(creator_id, lower(sku))` where SKU is non-null and nonblank.
  - `kp_product_variants_id_product_id_creator_id_key`: unique on `(id, product_id, creator_id)`.
- Existing product composite uniqueness includes `kp_products_id_creator_id_key` on `(id, creator_id)`; product/variant ownership relationship must be preserved.
- All 11 marketplace relations are owned by `postgres`; private relation ACLs observed as owner-only. Public marketplace tables have role-specific ACLs; retain and reconcile exact grants rather than copying defaults.
- Marketplace policies call `private.kp_is_marketplace_admin()` and/or `private.kp_is_creator_member(uuid)`. Exact policy expressions were captured for the current public marketplace policies during this session, but the complete schema evidence package has not yet been assembled.
- Seven private `kp_*` functions were observed, all owned by `postgres`, SECURITY DEFINER, and configured with an empty search_path:
  - `kp_adjust_variant_inventory(uuid, integer, text)`
  - `kp_initialize_variant_inventory()` (trigger)
  - `kp_is_creator_member(uuid)`
  - `kp_is_marketplace_admin()`
  - `kp_review_creator_application(uuid, text, text, text)`
  - `kp_review_product(uuid, text, text)`
  - `kp_submit_product_for_review(uuid)`
- Function ACL observations: authenticated has EXECUTE on all above except the trigger-only initializer; initializer is owner-only. Exact ACL reconciliation remains required.
- Installed extensions observed: `pg_cron 1.6.4`, `pg_net 0.20.4`, `pg_stat_statements 1.11`, `pgcrypto 1.3`, `plpgsql 1.0`, `supabase_vault 0.3.1`, `uuid-ossp 1.1`.

## Candidate defects already confirmed by source inspection

1. Candidate foundation refers to `public.kp_marketplace_admins`, while production authority is `private.kp_marketplace_admins`.
2. Candidate foundation introduces product-level inventory, conflicting with existing variant-level `kp_variant_inventory`.
3. Candidate foundation assumes `kp_products.currency`, absent from production.
4. `CREATE TABLE IF NOT EXISTS` masks drift for existing foundation relations rather than validating their deployed definitions.
5. Legacy-shop archive/materializer SQL is bundled into the marketplace release include and must be separated.
6. Current bootstrap fixture is not a production-equivalent Supabase/PostgreSQL baseline.

## Safety boundary

No production writes, migrations, role changes, administrator provisioning, checkout changes, merges, or deployments were performed. Existing Timau Union FC shop remains untouched. PR #1 remains a draft. Release remains **NO-GO**.

## Missing before this can become a complete evidence package

- Full untruncated columns/defaults/identity/generated metadata for every relation.
- All exact constraints, indexes, policies, triggers, views, sequences, and dependencies.
- Full function definitions and exact function/schema/table/sequence grants, role memberships, and default privileges.
- Complete statement-by-statement candidate SQL inventory and reconciliation.
- Reconstructable sanitized PG17.11 baseline and exact migration execution/tests on PostgreSQL 17.11.
- Actual artifact SHA-256 manifest and independent reproduction log.
