# Exact marketplace index definitions — batch 17 (2026-12-16)

Read-only pg_index / pg_get_indexdef capture from Supabase PostgreSQL 17.11.0.003, project `owvvimydkjsjlrmnzvdi`. Scope: all indexes on the 11 scoped marketplace relations. All 25 returned indexes were valid and ready.

## private
- `kp_creator_application_notes_pkey`: UNIQUE btree (id)
- `kp_inventory_events_pkey`: UNIQUE btree (id)
- `kp_inventory_events_variant_idx`: btree (variant_id, created_at DESC)
- `kp_marketplace_admins_pkey`: UNIQUE btree (user_id)
- `kp_marketplace_audit_entity_idx`: btree (entity_type, entity_id, created_at DESC)
- `kp_marketplace_audit_pkey`: UNIQUE btree (id)

## public
- `kp_categories_pkey`: UNIQUE btree (id)
- `kp_categories_slug_key`: UNIQUE btree (slug)
- `kp_creator_applications_applicant_user_id_key`: UNIQUE btree (applicant_user_id)
- `kp_creator_applications_pkey`: UNIQUE btree (id)
- `kp_creator_applications_review_idx`: btree (status, created_at)
- `kp_creator_members_pkey`: UNIQUE btree (creator_id, user_id)
- `kp_creator_members_user_idx`: btree (user_id, status)
- `kp_creators_pkey`: UNIQUE btree (id)
- `kp_creators_slug_key`: UNIQUE btree (slug)
- `kp_product_variants_id_product_id_creator_id_key`: UNIQUE btree (id, product_id, creator_id)
- `kp_product_variants_pkey`: UNIQUE btree (id)
- `kp_variant_combination_unique`: UNIQUE btree (product_id, COALESCE(lower(btrim(size_label)), ''), COALESCE(lower(btrim(color_label)), ''), attributes)
- `kp_variant_sku_unique`: UNIQUE btree (creator_id, lower(sku)) WHERE sku IS NOT NULL AND btrim(sku) <> ''
- `kp_products_creator_id_slug_key`: UNIQUE btree (creator_id, slug)
- `kp_products_creator_idx`: btree (creator_id, status)
- `kp_products_discovery_idx`: btree (status, category_id, created_at DESC)
- `kp_products_id_creator_id_key`: UNIQUE btree (id, creator_id)
- `kp_products_pkey`: UNIQUE btree (id)
- `kp_variant_inventory_pkey`: UNIQUE btree (variant_id)

## Important preservation notes
Expression and partial indexes are part of the deployed schema contract. In particular, the normalized variant-combination unique index and partial creator/SKU unique index must be preserved exactly; a plain-column replacement is not equivalent. The variant inventory primary key is variant_id.

No data rows were queried. No production writes or candidate SQL changes were made.
