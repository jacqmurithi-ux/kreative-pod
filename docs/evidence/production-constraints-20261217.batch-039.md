# Production constraint evidence — batch 039 (constraint ordinals 381–390)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total: 517 constraints in public/private (same captured catalog inventory; this query returned the requested ordinal window).
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 381 | 19643 | `public.match_attendance` (19637) | match_attendance_attendance_count_check | c | 19637 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (attendance_count >= 0) |
| 382 | 19650 | `public.match_attendance` (19637) | match_attendance_fixture_id_fkey | f | 19637 | 17887 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (fixture_id) REFERENCES private.club_records(id) ON DELETE CASCADE |
| 383 | 19649 | `public.match_attendance` (19637) | match_attendance_fixture_id_key | u | 19637 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (fixture_id) |
| 384 | 19647 | `public.match_attendance` (19637) | match_attendance_pkey | p | 19637 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 385 | 19655 | `public.match_attendance` (19637) | match_attendance_recorded_by_fkey | f | 19637 | 16495 | {4} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (recorded_by) REFERENCES auth.users(id) |
| 386 | 21200 | `public.public_partners` (21193) | public_partners_pkey | p | 21193 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 387 | 21954 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_actor_id_fkey | f | 21936 | 16495 | {6} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (actor_id) REFERENCES auth.users(id) |
| 388 | 21943 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_new_status_check | c | 21936 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (new_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| 389 | 21944 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_note_check | c | 21936 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (length(note) <= 500) |
| 390 | 21949 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_order_id_fkey | f | 21936 | 21687 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE RESTRICT |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
