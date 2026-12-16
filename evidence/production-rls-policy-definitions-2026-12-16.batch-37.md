# Production marketplace RLS policy definitions — batch 37

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Source: read-only `pg_policies` catalogue query.
- Scope cross-check: a separate unbounded count query returned 16 marketplace policies, all in schema `public`.
- This artifact preserves the returned policy name, permissiveness, role list, command, USING expression (`qual`) and WITH CHECK expression.
- No production writes.

## Capture query

```sql
SELECT schemaname, tablename, policyname, permissive, roles,
       cmd, qual, with_check
FROM pg_policies
WHERE tablename LIKE 'kp_%'
ORDER BY schemaname, tablename, policyname;
```

## Raw policy records

| Schema | Table | Policy | Permissive | Roles | Command | USING | WITH CHECK |
|---|---|---|---|---|---|---|---|
| public | kp_categories | kp_categories_active_read | PERMISSIVE | {anon,authenticated} | SELECT | `active` | NULL |
| public | kp_creator_applications | kp_applicant_or_admin_read_applications | PERMISSIVE | {authenticated} | SELECT | `((applicant_user_id = ( SELECT auth.uid() AS uid)) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | NULL |
| public | kp_creator_applications | kp_applicant_submit | PERMISSIVE | {authenticated} | INSERT | NULL | `((applicant_user_id = ( SELECT auth.uid() AS uid)) AND (status = 'submitted'::text) AND (reviewer_user_id IS NULL) AND (reviewed_at IS NULL))` |
| public | kp_creator_members | kp_creator_membership_read | PERMISSIVE | {authenticated} | SELECT | `((user_id = ( SELECT auth.uid() AS uid)) OR private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | NULL |
| public | kp_creators | kp_creator_member_read | PERMISSIVE | {authenticated} | SELECT | `(private.kp_is_creator_member(id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | NULL |
| public | kp_creators | kp_creators_public_active_read | PERMISSIVE | {anon,authenticated} | SELECT | `(status = 'active'::text)` | NULL |
| public | kp_product_variants | kp_variants_creator_insert | PERMISSIVE | {authenticated} | INSERT | NULL | `(private.kp_is_creator_member(creator_id) AND (EXISTS ( SELECT 1 FROM kp_products p WHERE ((p.id = kp_product_variants.product_id) AND (p.creator_id = kp_product_variants.creator_id) AND (p.status = ANY (ARRAY['draft'::text, 'pending_review'::text]))))))` |
| public | kp_product_variants | kp_variants_creator_read | PERMISSIVE | {authenticated} | SELECT | `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | NULL |
| public | kp_product_variants | kp_variants_creator_update | PERMISSIVE | {authenticated} | UPDATE | `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | `((private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin)) AND (EXISTS ( SELECT 1 FROM kp_products p WHERE ((p.id = kp_product_variants.product_id) AND (p.creator_id = kp_product_variants.creator_id) AND (p.status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'rejected'::text]))))))` |
| public | kp_product_variants | kp_variants_public_catalogue_read | PERMISSIVE | {anon,authenticated} | SELECT | `(EXISTS ( SELECT 1 FROM (kp_products p JOIN kp_creators c ON ((c.id = p.creator_id))) WHERE ((p.id = kp_product_variants.product_id) AND (p.status = 'published'::text) AND (c.status = 'active'::text))))` | NULL |
| public | kp_products | kp_products_creator_insert | PERMISSIVE | {authenticated} | INSERT | NULL | `(private.kp_is_creator_member(creator_id) AND (status = 'draft'::text))` |
| public | kp_products | kp_products_creator_read | PERMISSIVE | {authenticated} | SELECT | `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin) OR ((status = 'published'::text) AND (EXISTS ( SELECT 1 FROM kp_creators c WHERE ((c.id = kp_products.creator_id) AND (c.status = 'active'::text))))))` | NULL |
| public | kp_products | kp_products_creator_update | PERMISSIVE | {authenticated} | UPDATE | `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | `(private.kp_is_creator_member(creator_id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` |
| public | kp_products | kp_products_public_catalogue_read | PERMISSIVE | {anon,authenticated} | SELECT | `((status = 'published'::text) AND (EXISTS ( SELECT 1 FROM kp_creators c WHERE ((c.id = kp_products.creator_id) AND (c.status = 'active'::text)))))` | NULL |
| public | kp_variant_inventory | kp_inventory_creator_read | PERMISSIVE | {authenticated} | SELECT | `((EXISTS ( SELECT 1 FROM kp_product_variants v WHERE ((v.id = kp_variant_inventory.variant_id) AND private.kp_is_creator_member(v.creator_id)))) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))` | NULL |
| public | kp_variant_inventory | kp_inventory_public_catalogue_read | PERMISSIVE | {anon,authenticated} | SELECT | `(EXISTS ( SELECT 1 FROM ((kp_product_variants v JOIN kp_products p ON ((p.id = v.product_id))) JOIN kp_creators c ON ((c.id = p.creator_id))) WHERE ((v.id = kp_variant_inventory.variant_id) AND (p.status = 'published'::text) AND (c.status = 'active'::text))))` | NULL |

## Completeness check

```sql
SELECT schemaname, count(*) AS policy_count
FROM pg_policies
WHERE tablename LIKE 'kp_%'
GROUP BY schemaname
ORDER BY schemaname;
```

Returned row: `public | 16`.

This is the complete set returned by the current name filter and count query. It does not assert that unrelated policies outside `kp_%` tables are part of this marketplace scope. Policy role OID resolution and exact catalog-level policy expressions remain subject to reconciliation against prior policy batches.

No production writes, candidate SQL changes, admin provisioning, merges or deployments were performed.
