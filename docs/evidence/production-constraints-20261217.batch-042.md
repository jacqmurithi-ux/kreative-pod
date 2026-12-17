# Production constraint evidence — batch 042 (constraint ordinals 411–420)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 411 | 21702 | `public.shop_orders` (21687) | shop_orders_currency_check | c | 21687 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (currency = 'KES'::text) |
| 412 | 21698 | `public.shop_orders` (21687) | shop_orders_customer_email_check | c | 21687 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(customer_email)) >= 5 AND length(btrim(customer_email)) <= 254) |
| 413 | 22018 | `public.shop_orders` (21687) | shop_orders_customer_id_fkey | f | 21687 | 16495 | {21} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (customer_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 414 | 21697 | `public.shop_orders` (21687) | shop_orders_customer_name_check | c | 21687 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(customer_name)) >= 2 AND length(btrim(customer_name)) <= 160) |
| 415 | 21699 | `public.shop_orders` (21687) | shop_orders_customer_phone_check | c | 21687 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(customer_phone)) >= 7 AND length(btrim(customer_phone)) <= 32) |
| 416 | 21701 | `public.shop_orders` (21687) | shop_orders_delivery_details_check | c | 21687 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (length(delivery_details) <= 1000) |
| 417 | 21700 | `public.shop_orders` (21687) | shop_orders_fulfillment_check | c | 21687 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (fulfillment = ANY (ARRAY['pickup'::text, 'delivery'::text])) |
| 418 | 21935 | `public.shop_orders` (21687) | shop_orders_fulfillment_status_check | c | 21687 | 0 | {14} | — | yes | no | no | yes | 0 | no | CHECK (fulfillment_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| 419 | 21710 | `public.shop_orders` (21687) | shop_orders_order_number_key | u | 21687 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (order_number) |
| 420 | 21708 | `public.shop_orders` (21687) | shop_orders_pkey | p | 21687 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
