# Production constraint evidence — batch 040 (constraint ordinals 391–400)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog inventory: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 391 | 21948 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_pkey | p | 21936 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 392 | 21942 | `public.shop_fulfillment_events` (21936) | shop_fulfillment_events_previous_status_check | c | 21936 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (previous_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| 393 | 21997 | `public.shop_hero_collages` (21980) | shop_hero_collages_button_label_check | c | 21980 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (char_length(button_label) >= 1 AND char_length(button_label) <= 60) |
| 394 | 22003 | `public.shop_hero_collages` (21980) | shop_hero_collages_created_by_fkey | f | 21980 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 395 | 21996 | `public.shop_hero_collages` (21980) | shop_hero_collages_description_check | c | 21980 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (char_length(description) <= 500) |
| 396 | 21994 | `public.shop_hero_collages` (21980) | shop_hero_collages_eyebrow_check | c | 21980 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (char_length(eyebrow) >= 1 AND char_length(eyebrow) <= 120) |
| 397 | 21995 | `public.shop_hero_collages` (21980) | shop_hero_collages_headline_check | c | 21980 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (char_length(headline) >= 1 AND char_length(headline) <= 180) |
| 398 | 21998 | `public.shop_hero_collages` (21980) | shop_hero_collages_images_check | c | 21980 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (jsonb_typeof(images) = 'array'::text AND jsonb_array_length(images) >= 1 AND jsonb_array_length(images) <= 6) |
| 399 | 22002 | `public.shop_hero_collages` (21980) | shop_hero_collages_pkey | p | 21980 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 400 | 21993 | `public.shop_hero_collages` (21980) | shop_hero_collages_title_check | c | 21980 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (char_length(title) >= 1 AND char_length(title) <= 120) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
