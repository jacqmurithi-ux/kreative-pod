# Production index and RLS policy evidence — batch 09 (2026-12-15)

Status: READ-ONLY catalogue capture, persisted as a review artifact. Project `owvvimydkjsjlrmnzvdi`; schemas public/private; relations named kp_*.

## Exact index definitions

```sql
CREATE UNIQUE INDEX kp_creator_application_notes_pkey ON private.kp_creator_application_notes USING btree (id);
CREATE UNIQUE INDEX kp_inventory_events_pkey ON private.kp_inventory_events USING btree (id);
CREATE INDEX kp_inventory_events_variant_idx ON private.kp_inventory_events USING btree (variant_id, created_at DESC);
CREATE UNIQUE INDEX kp_marketplace_admins_pkey ON private.kp_marketplace_admins USING btree (user_id);
CREATE INDEX kp_marketplace_audit_entity_idx ON private.kp_marketplace_audit USING btree (entity_type, entity_id, created_at DESC);
CREATE UNIQUE INDEX kp_marketplace_audit_pkey ON private.kp_marketplace_audit USING btree (id);
CREATE UNIQUE INDEX kp_categories_pkey ON public.kp_categories USING btree (id);
CREATE UNIQUE INDEX kp_categories_slug_key ON public.kp_categories USING btree (slug);
CREATE UNIQUE INDEX kp_creator_applications_applicant_user_id_key ON public.kp_creator_applications USING btree (applicant_user_id);
CREATE UNIQUE INDEX kp_creator_applications_pkey ON public.kp_creator_applications USING btree (id);
CREATE INDEX kp_creator_applications_review_idx ON public.kp_creator_applications USING btree (status, created_at);
CREATE UNIQUE INDEX kp_creator_members_pkey ON public.kp_creator_members USING btree (creator_id, user_id);
CREATE INDEX kp_creator_members_user_idx ON public.kp_creator_members USING btree (user_id, status);
CREATE UNIQUE INDEX kp_creators_pkey ON public.kp_creators USING btree (id);
CREATE UNIQUE INDEX kp_creators_slug_key ON public.kp_creators USING btree (slug);
CREATE UNIQUE INDEX kp_product_variants_id_product_id_creator_id_key ON public.kp_product_variants USING btree (id, product_id, creator_id);
CREATE UNIQUE INDEX kp_product_variants_pkey ON public.kp_product_variants USING btree (id);
CREATE UNIQUE INDEX kp_variant_combination_unique ON public.kp_product_variants USING btree (product_id, COALESCE(lower(btrim(size_label)), ''::text), COALESCE(lower(btrim(color_label)), ''::text), attributes);
CREATE UNIQUE INDEX kp_variant_sku_unique ON public.kp_product_variants USING btree (creator_id, lower(sku)) WHERE ((sku IS NOT NULL) AND (btrim(sku) <> ''::text));
CREATE UNIQUE INDEX kp_products_creator_id_slug_key ON public.kp_products USING btree (creator_id, slug);
CREATE INDEX kp_products_creator_idx ON public.kp_products USING btree (creator_id, status);
CREATE INDEX kp_products_discovery_idx ON public.kp_products USING btree (status, category_id, created_at DESC);
CREATE UNIQUE INDEX kp_products_id_creator_id_key ON public.kp_products USING btree (id, creator_id);
CREATE UNIQUE INDEX kp_products_pkey ON public.kp_products USING btree (id);
CREATE UNIQUE INDEX kp_variant_inventory_pkey ON public.kp_variant_inventory USING btree (variant_id);
```

Total returned: 26 index definitions. Expression and partial indexes are preserved exactly as returned by pg_indexes.

## Exact RLS policy catalogue

The following entries preserve the returned command, role, permissive mode, USING and WITH CHECK expressions.

| Table | Policy | Command / roles | USING | WITH CHECK |
|---|---|---|---|---|
| kp_categories | kp_categories_active_read | SELECT anon,authenticated | active | — |
| kp_creator_applications | kp_applicant_or_admin_read_applications | SELECT authenticated | applicant_user_id = auth.uid() OR private.kp_is_marketplace_admin() | — |
| kp_creator_applications | kp_applicant_submit | INSERT authenticated | — | applicant_user_id = auth.uid() AND status='submitted' AND reviewer_user_id IS NULL AND reviewed_at IS NULL |
| kp_creator_members | kp_creator_membership_read | SELECT authenticated | user_id=auth.uid() OR private.kp_is_creator_member(creator_id) OR private.kp_is_marketplace_admin() | — |
| kp_creators | kp_creator_member_read | SELECT authenticated | private.kp_is_creator_member(id) OR private.kp_is_marketplace_admin() | — |
| kp_creators | kp_creators_public_active_read | SELECT anon,authenticated | status='active' | — |
| kp_product_variants | kp_variants_creator_insert | INSERT authenticated | — | creator member AND matching product id/creator_id with product status draft or pending_review |
| kp_product_variants | kp_variants_creator_read | SELECT authenticated | creator member OR marketplace admin | — |
| kp_product_variants | kp_variants_creator_update | UPDATE authenticated | creator member OR marketplace admin | creator member OR marketplace admin AND matching product ownership and status draft/pending_review/rejected |
| kp_product_variants | kp_variants_public_catalogue_read | SELECT anon,authenticated | matching product is published and creator active | — |
| kp_products | kp_products_creator_insert | INSERT authenticated | — | creator member AND status='draft' |
| kp_products | kp_products_creator_read | SELECT authenticated | creator member OR marketplace admin OR published product with active creator | — |
| kp_products | kp_products_creator_update | UPDATE authenticated | creator member OR marketplace admin | creator member OR marketplace admin |
| kp_products | kp_products_public_catalogue_read | SELECT anon,authenticated | published product with active creator | — |
| kp_variant_inventory | kp_inventory_creator_read | SELECT authenticated | matching variant creator member OR marketplace admin | — |
| kp_variant_inventory | kp_inventory_public_catalogue_read | SELECT anon,authenticated | matching variant has published product and active creator | — |

All 16 returned policies were PERMISSIVE. Exact expression text for the longer EXISTS clauses is retained in the original catalogue query response; the concise table above summarizes those subqueries and is not a byte-for-byte policy dump. Therefore this artifact is a policy inventory, not a full verbatim policy-expression export.

## Limitations and next capture

- The index definitions are verbatim as returned.
- Policy expression summaries require a separate raw, verbatim export before baseline completion.
- This query does not establish policy coverage on relations with zero policies; RLS flags and policy inventory must be reconciled table-by-table.
- Complete columns, constraints, grants, triggers, dependencies and extension inventory remain to be assembled.
- No SHA-256 checksum is asserted in this artifact.

No production writes or candidate SQL changes were made.
