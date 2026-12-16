# Function dependency manifest — batch 19 (2026-12-16)

Read-only pg_depend query for all seven private.kp_* functions. PostgreSQL 17.11.0.003, project owvvimydkjsjlrmnzvdi.

## Trigger dependency
- private.kp_initialize_variant_inventory() → trigger kp_variant_inventory_initialize on public.kp_product_variants.

## Policy dependencies
- private.kp_is_creator_member(uuid) is referenced by policies:
  - kp_creator_member_read on public.kp_creators
  - kp_creator_membership_read on public.kp_creator_members
  - kp_inventory_creator_read on public.kp_variant_inventory
  - kp_products_creator_insert, kp_products_creator_read, kp_products_creator_update on public.kp_products
  - kp_variants_creator_insert, kp_variants_creator_read, kp_variants_creator_update on public.kp_product_variants
- private.kp_is_marketplace_admin() is referenced by policies:
  - kp_applicant_or_admin_read_applications on public.kp_creator_applications
  - kp_creator_member_read on public.kp_creators
  - kp_creator_membership_read on public.kp_creator_members
  - kp_inventory_creator_read on public.kp_variant_inventory
  - kp_products_creator_read, kp_products_creator_update on public.kp_products
  - kp_variants_creator_read, kp_variants_creator_update on public.kp_product_variants

The dependency catalogue returns separate rows for USING and WITH CHECK expressions where both reference a helper. The repeated policy names therefore do not indicate duplicate policies.

No pg_depend dependents were returned for the other five marketplace functions in this scoped query. That does not prove absence of application-level callers or dynamic SQL references.

## Scope limitation
This manifest covers pg_depend dependents of the seven functions and captures trigger/policy class references. It does not cover dependencies of the function bodies' referenced objects, external application references, or all cross-catalog dependency directions. Additional catalog classes and extension dependencies remain to be exported.

No production writes or candidate SQL changes were made.
