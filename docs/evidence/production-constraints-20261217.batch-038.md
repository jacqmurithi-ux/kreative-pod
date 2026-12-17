# Production constraint evidence — batch 038 (constraint ordinals 371–380)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 371–380.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 371 | 22243 | `public.kp_products` (22222) | kp_products_id_creator_id_key | u | 22222 | 0 | {1,2} | — | yes | no | no | yes | 0 | yes | UNIQUE (id, creator_id) |
| 372 | 22239 | `public.kp_products` (22222) | kp_products_pkey | p | 22222 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 373 | 22233 | `public.kp_products` (22222) | kp_products_price_kes_check | c | 22222 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (price_kes >= 0) |
| 374 | 22231 | `public.kp_products` (22222) | kp_products_slug_check | c | 22222 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| 375 | 22234 | `public.kp_products` (22222) | kp_products_status_check | c | 22222 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'published'::text, 'rejected'::text, 'archived'::text])) |
| 376 | 22230 | `public.kp_products` (22222) | kp_products_title_check | c | 22222 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(title)) >= 2 AND char_length(btrim(title)) <= 160) |
| 377 | 22285 | `public.kp_variant_inventory` (22278) | kp_variant_inventory_check | c | 22278 | 0 | {3,2} | — | yes | no | no | yes | 0 | no | CHECK (quantity_reserved >= 0 AND quantity_reserved <= quantity_on_hand) |
| 378 | 22287 | `public.kp_variant_inventory` (22278) | kp_variant_inventory_pkey | p | 22278 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (variant_id) |
| 379 | 22284 | `public.kp_variant_inventory` (22278) | kp_variant_inventory_quantity_on_hand_check | c | 22278 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (quantity_on_hand >= 0) |
| 380 | 22288 | `public.kp_variant_inventory` (22278) | kp_variant_inventory_variant_id_fkey | f | 22278 | 22256 | {1} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
