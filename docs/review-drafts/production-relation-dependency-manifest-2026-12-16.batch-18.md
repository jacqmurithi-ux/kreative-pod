# Relation dependency manifest — batch 18 (2026-12-16)

Read-only pg_depend query, scoped to all public/private kp_* relations and relation-class dependents. PostgreSQL 17.11.0.003, project owvvimydkjsjlrmnzvdi.

## Captured relation dependencies

- public.kp_categories → TOAST relation pg_toast.pg_toast_22203.
- public.kp_creator_applications → index kp_creator_applications_review_idx (two attribute-level dependency rows); TOAST pg_toast.pg_toast_22122.
- public.kp_creator_members → index kp_creator_members_user_idx (two attribute-level dependency rows); TOAST pg_toast.pg_toast_22079.
- public.kp_creators → TOAST pg_toast.pg_toast_22063.
- public.kp_product_variants → index kp_variant_combination_unique (four attribute-level dependency rows); index kp_variant_sku_unique (three attribute-level dependency rows); TOAST pg_toast.pg_toast_22256.
- public.kp_products → index kp_products_creator_idx (two attribute-level dependency rows); index kp_products_discovery_idx (three attribute-level dependency rows); TOAST pg_toast.pg_toast_22222.
- private.kp_creator_application_notes → TOAST pg_toast.pg_toast_22154.
- private.kp_inventory_events → index private.kp_inventory_events_variant_idx (two attribute-level dependency rows); TOAST pg_toast.pg_toast_22293.
- private.kp_marketplace_admins → TOAST pg_toast.pg_toast_22102.
- private.kp_marketplace_audit → index private.kp_marketplace_audit_entity_idx (three attribute-level dependency rows); TOAST pg_toast.pg_toast_22174.

The index dependencies are attribute-level rows; repeated index names represent separate referenced attributes, not duplicate indexes. This output includes relation-class dependents only. It intentionally excludes other dependency classes and is not the complete cross-catalog manifest.

No production writes or candidate SQL changes were made.
