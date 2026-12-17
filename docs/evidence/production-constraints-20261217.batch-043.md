# Production constraint evidence — batch 043 (constraint ordinals 421–430)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 421 | 21704 | `public.shop_orders` (21687) | shop_orders_status_check | c | 21687 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['pending_payment'::text, 'paid'::text, 'payment_review'::text, 'payment_failed'::text, 'expired'::text, 'cancelled'::text, 'fulfilled'::text])) |
| 422 | 21745 | `public.shop_payments` (21736) | shop_payments_amount_kes_check | c | 21736 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (amount_kes > 0::numeric) |
| 423 | 21755 | `public.shop_payments` (21736) | shop_payments_order_id_fkey | f | 21736 | 21687 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE CASCADE |
| 424 | 21752 | `public.shop_payments` (21736) | shop_payments_order_id_key | u | 21736 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (order_id) |
| 425 | 21750 | `public.shop_payments` (21736) | shop_payments_pkey | p | 21736 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 426 | 21744 | `public.shop_payments` (21736) | shop_payments_provider_check | c | 21736 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (provider = 'paystack'::text) |
| 427 | 21754 | `public.shop_payments` (21736) | shop_payments_reference_key | u | 21736 | 0 | {4} | — | yes | no | no | yes | 0 | yes | UNIQUE (reference) |
| 428 | 21746 | `public.shop_payments` (21736) | shop_payments_status_check | c | 21736 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['initialized'::text, 'success'::text, 'failed'::text])) |
| 429 | 21933 | `public.shop_products` (21655) | shop_products_category_check | c | 21655 | 0 | {12} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(category)) >= 1 AND length(btrim(category)) <= 80) |
| 430 | 21920 | `public.shop_products` (21655) | shop_products_color_options_check | c | 21655 | 0 | {16} | — | yes | no | no | yes | 0 | no | CHECK (cardinality(color_options) <= 20 AND array_position(color_options, ''::text) IS NULL) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
