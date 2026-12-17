# Production constraint evidence — batch 041 (constraint ordinals 401–410)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 401 | 22008 | `public.shop_hero_collages` (21980) | shop_hero_collages_updated_by_fkey | f | 21980 | 16495 | {10} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 402 | 21971 | `public.shop_kenya_public_holidays` (21964) | shop_kenya_public_holidays_pkey | p | 21964 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (holiday_date) |
| 403 | 21928 | `public.shop_order_items` (21713) | shop_order_items_customization_check | c | 21713 | 0 | {12,10,11} | — | yes | no | no | yes | 0 | no | CHECK (customization_fee_kes >= 0::numeric AND (custom_name IS NULL OR length(custom_name) >= 1 AND length(custom_name) <= 10) AND (custom_number IS NULL OR custom_number ~ '^[0-9]{1,2}$'::text)) |
| 404 | 21719 | `public.shop_order_items` (21713) | shop_order_items_line_total_kes_check | c | 21713 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (line_total_kes > 0::numeric) |
| 405 | 21724 | `public.shop_order_items` (21713) | shop_order_items_order_id_fkey | f | 21713 | 21687 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE CASCADE |
| 406 | 21723 | `public.shop_order_items` (21713) | shop_order_items_pkey | p | 21713 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 407 | 21729 | `public.shop_order_items` (21713) | shop_order_items_product_id_fkey | f | 21713 | 21655 | {3} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (product_id) REFERENCES shop_products(id) |
| 408 | 21718 | `public.shop_order_items` (21713) | shop_order_items_quantity_check | c | 21713 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (quantity >= 1 AND quantity <= 50) |
| 409 | 21717 | `public.shop_order_items` (21713) | shop_order_items_unit_price_kes_check | c | 21713 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (unit_price_kes > 0::numeric) |
| 410 | 21703 | `public.shop_orders` (21687) | shop_orders_amount_kes_check | c | 21687 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (amount_kes > 0::numeric) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
