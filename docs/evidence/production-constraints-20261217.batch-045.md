# Production constraint evidence — batch 045 (constraint ordinals 441–450)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 441 | 21819 | `public.shop_stock_movements` (21814) | shop_stock_movements_movement_type_check | c | 21814 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (movement_type = ANY (ARRAY['opening_stock'::text, 'adjustment'::text, 'sale'::text])) |
| 442 | 21833 | `public.shop_stock_movements` (21814) | shop_stock_movements_order_id_fkey | f | 21814 | 21687 | {8} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE RESTRICT |
| 443 | 21827 | `public.shop_stock_movements` (21814) | shop_stock_movements_pkey | p | 21814 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 444 | 21828 | `public.shop_stock_movements` (21814) | shop_stock_movements_product_id_fkey | f | 21814 | 21655 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (product_id) REFERENCES shop_products(id) ON DELETE RESTRICT |
| 445 | 21822 | `public.shop_stock_movements` (21814) | shop_stock_movements_quantity_after_check | c | 21814 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (quantity_after >= 0) |
| 446 | 21821 | `public.shop_stock_movements` (21814) | shop_stock_movements_quantity_before_check | c | 21814 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (quantity_before >= 0) |
| 447 | 21820 | `public.shop_stock_movements` (21814) | shop_stock_movements_quantity_change_check | c | 21814 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (quantity_change <> 0) |
| 448 | 21823 | `public.shop_stock_movements` (21814) | shop_stock_movements_reason_check | c | 21814 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(reason)) >= 2 AND length(btrim(reason)) <= 500) |
| 449 | 20896 | `public.social_followers` (20887) | social_followers_followers_count_check | c | 20887 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (followers_count >= 0) |
| 450 | 20895 | `public.social_followers` (20887) | social_followers_month_check | c | 20887 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (EXTRACT(day FROM month) = 1::numeric) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
