# Production constraint evidence — batch 044 (constraint ordinals 431–440)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 431 | 21672 | `public.shop_products` (21655) | shop_products_created_by_fkey | f | 21655 | 16495 | {8} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 432 | 21926 | `public.shop_products` (21655) | shop_products_customization_fee_check | c | 21655 | 0 | {18,17} | — | yes | no | no | yes | 0 | no | CHECK ((customization_fee_kes IS NULL OR customization_fee_kes >= 0::numeric) AND (customization_enabled = false OR customization_fee_kes IS NOT NULL)) |
| 433 | 21665 | `public.shop_products` (21655) | shop_products_description_check | c | 21655 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(description) <= 3000) |
| 434 | 21664 | `public.shop_products` (21655) | shop_products_name_check | c | 21655 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(name)) >= 2 AND length(btrim(name)) <= 160) |
| 435 | 21671 | `public.shop_products` (21655) | shop_products_pkey | p | 21655 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 436 | 21666 | `public.shop_products` (21655) | shop_products_price_kes_check | c | 21655 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (price_kes > 0::numeric) |
| 437 | 21919 | `public.shop_products` (21655) | shop_products_size_options_check | c | 21655 | 0 | {15} | — | yes | no | no | yes | 0 | no | CHECK (cardinality(size_options) <= 10 AND size_options <@ ARRAY['Small'::text, 'Medium'::text, 'Large'::text, '2XL'::text, '3XL'::text]) |
| 438 | 21667 | `public.shop_products` (21655) | shop_products_stock_quantity_check | c | 21655 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (stock_quantity >= 0) |
| 439 | 21677 | `public.shop_products` (21655) | shop_products_updated_by_fkey | f | 21655 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 440 | 21838 | `public.shop_stock_movements` (21814) | shop_stock_movements_actor_id_fkey | f | 21814 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (actor_id) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
