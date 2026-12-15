# Verbatim production RLS policy expressions — batch 10 (2026-12-15)

Read-only pg_policies capture. Project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.0.003. This artifact contains the returned USING and WITH CHECK expressions for all 16 policies on the 11 scoped marketplace relations.

## public.kp_categories

- `kp_categories_active_read`; PERMISSIVE; roles {anon,authenticated}; SELECT
  - USING: `active`
  - WITH CHECK: NULL

## public.kp_creator_applications

- `kp_applicant_or_admin_read_applications`; PERMISSIVE; roles {authenticated}; SELECT
  - USING: `((applicant_user_id = ( SELECT auth.uid() AS uid)) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK: NULL
- `kp_applicant_submit`; PERMISSIVE; roles {authenticated}; INSERT
  - USING: NULL
  - WITH CHECK: `((applicant_user_id = ( SELECT auth.uid() AS uid)) AND (status = 'submitted'::text) AND (reviewer_user_id IS NULL) AND (reviewed_at IS NULL))`

## public.kp_creator_members

- `kp_creator_membership_read`; PERMISSIVE; roles {authenticated}; SELECT
  - USING: `((user_id = ( SELECT auth.uid() AS uid)) OR private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK: NULL

## public.kp_creators

- `kp_creator_member_read`; PERMISSIVE; roles {authenticated}; SELECT
  - USING: `(private.kp_is_creator_member(id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK: NULL
- `kp_creators_public_active_read`; PERMISSIVE; roles {anon,authenticated}; SELECT
  - USING: `(status = 'active'::text)`
  - WITH CHECK: NULL

## public.kp_product_variants

- `kp_variants_creator_insert`; PERMISSIVE; roles {authenticated}; INSERT
  - USING: NULL
  - WITH CHECK:
```sql
(private.kp_is_creator_member(creator_id) AND (EXISTS ( SELECT 1
   FROM kp_products p
  WHERE ((p.id = kp_product_variants.product_id) AND (p.creator_id = kp_product_variants.creator_id) AND (p.status = ANY (ARRAY['draft'::text, 'pending_review'::text]))))))
```
- `kp_variants_creator_read`; PERMISSIVE; roles {authenticated}; SELECT
  - USING: `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK: NULL
- `kp_variants_creator_update`; PERMISSIVE; roles {authenticated}; UPDATE
  - USING: `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK:
```sql
((private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin)) AND (EXISTS ( SELECT 1
   FROM kp_products p
  WHERE ((p.id = kp_product_variants.product_id) AND (p.creator_id = kp_product_variants.creator_id) AND (p.status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'rejected'::text]))))))
```
- `kp_variants_public_catalogue_read`; PERMISSIVE; roles {anon,authenticated}; SELECT
  - USING:
```sql
(EXISTS ( SELECT 1
   FROM (kp_products p
     JOIN kp_creators c ON ((c.id = p.creator_id)))
  WHERE ((p.id = kp_product_variants.product_id) AND (p.status = 'published'::text) AND (c.status = 'active'::text))))
```
  - WITH CHECK: NULL

## public.kp_products

- `kp_products_creator_insert`; PERMISSIVE; roles {authenticated}; INSERT
  - USING: NULL
  - WITH CHECK: `(private.kp_is_creator_member(creator_id) AND (status = 'draft'::text))`
- `kp_products_creator_read`; PERMISSIVE; roles {authenticated}; SELECT
  - USING:
```sql
(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin) OR ((status = 'published'::text) AND (EXISTS ( SELECT 1
   FROM kp_creators c
  WHERE ((c.id = kp_products.creator_id) AND (c.status = 'active'::text))))))
```
  - WITH CHECK: NULL
- `kp_products_creator_update`; PERMISSIVE; roles {authenticated}; UPDATE
  - USING: `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
  - WITH CHECK: `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`
- `kp_products_public_catalogue_read`; PERMISSIVE; roles {anon,authenticated}; SELECT
  - USING:
```sql
((status = 'published'::text) AND (EXISTS ( SELECT 1
   FROM kp_creators c
  WHERE ((c.id = kp_products.creator_id) AND (c.status = 'active'::text))))
```
  - WITH CHECK: NULL

## public.kp_variant_inventory

- `kp_inventory_creator_read`; PERMISSIVE; roles {authenticated}; SELECT
  - USING:
```sql
((EXISTS ( SELECT 1
   FROM kp_product_variants v
  WHERE ((v.id = kp_variant_inventory.variant_id) AND private.kp_is_creator_member(v.creator_id)))) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))
```
  - WITH CHECK: NULL
- `kp_inventory_public_catalogue_read`; PERMISSIVE; roles {anon,authenticated}; SELECT
  - USING:
```sql
(EXISTS ( SELECT 1
   FROM ((kp_product_variants v
     JOIN kp_products p ON ((p.id = v.product_id)))
     JOIN kp_creators c ON ((c.id = p.creator_id)))
  WHERE ((v.id = kp_variant_inventory.variant_id) AND (p.status = 'published'::text) AND (c.status = 'active'::text))))
```
  - WITH CHECK: NULL

## Scope note
This is the complete returned policy set for the scoped 11 marketplace relations, represented by pg_policies. Policies do not exist on the private kp_* relations in this result. RLS enabled/forced flags and table ACLs are separate catalogue properties and must be reconciled independently.

No production writes or candidate SQL changes were made.
