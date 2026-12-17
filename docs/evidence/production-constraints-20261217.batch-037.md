# Production constraint evidence — batch 037 (constraint ordinals 361–370)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 361–370.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 361 | 22263 | `public.kp_product_variants` (22256) | kp_product_variants_attributes_check | c | 22256 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (jsonb_typeof(attributes) = 'object'::text) |
| 362 | 22270 | `public.kp_product_variants` (22256) | kp_product_variants_id_product_id_creator_id_key | u | 22256 | 0 | {1,2,3} | — | yes | no | no | yes | 0 | yes | UNIQUE (id, product_id, creator_id) |
| 363 | 22268 | `public.kp_product_variants` (22256) | kp_product_variants_pkey | p | 22256 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 364 | 22264 | `public.kp_product_variants` (22256) | kp_product_variants_price_override_kes_check | c | 22256 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (price_override_kes IS NULL OR price_override_kes >= 0) |
| 365 | 22271 | `public.kp_product_variants` (22256) | kp_product_variants_product_id_creator_id_fkey | f | 22256 | 22222 | {2,3} | {1,2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (product_id, creator_id) REFERENCES kp_products(id, creator_id) ON DELETE RESTRICT |
| 366 | 22249 | `public.kp_products` (22222) | kp_products_category_id_fkey | f | 22222 | 22203 | {3} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (category_id) REFERENCES kp_categories(id) ON DELETE SET NULL |
| 367 | 22235 | `public.kp_products` (22222) | kp_products_condition_check | c | 22222 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (condition = ANY (ARRAY['new'::text, 'used'::text, 'made_to_order'::text])) |
| 368 | 22244 | `public.kp_products` (22222) | kp_products_creator_id_fkey | f | 22222 | 22063 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT |
| 369 | 22241 | `public.kp_products` (22222) | kp_products_creator_id_slug_key | u | 22222 | 0 | {2,5} | — | yes | no | no | yes | 0 | yes | UNIQUE (creator_id, slug) |
| 370 | 22232 | `public.kp_products` (22222) | kp_products_description_check | c | 22222 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (char_length(description) <= 5000) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
