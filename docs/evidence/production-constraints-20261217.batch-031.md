# Production constraint evidence — batch 031 (constraint ordinals 301–310)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 301–310.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 301 | 18472 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_image_path_check | c | 18465 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(image_path) >= 1 AND length(image_path) <= 1000) |
| 302 | 18482 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_image_path_key | u | 18465 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (image_path) |
| 303 | 18622 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_link_url_check | c | 18465 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (link_url IS NULL OR length(link_url) <= 2000 AND link_url !~ '[[:cntrl:]]'::text AND POSITION((chr(92)) IN (link_url)) = 0 AND link_url ~* '^(https?://|/[^/])'::text) |
| 304 | 18476 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_order_index_check | c | 18465 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (order_index >= 0 AND order_index <= 2) |
| 305 | 18480 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_pkey | p | 18465 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 306 | 18488 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_updated_by_fkey | f | 18465 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 307 | 20674 | `public.kit_alerts` (20669) | kit_alerts_alert_type_check | c | 20669 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (alert_type = ANY (ARRAY['damaged'::text, 'missing'::text, 'unusable'::text, 'first_aid_incomplete'::text, 'first_aid_expired'::text])) |
| 308 | 20679 | `public.kit_alerts` (20669) | kit_alerts_kit_item_id_fkey | f | 20669 | 20559 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (kit_item_id) REFERENCES kit_items(id) ON DELETE CASCADE |
| 309 | 20678 | `public.kit_alerts` (20669) | kit_alerts_pkey | p | 20669 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 310 | 20684 | `public.kit_alerts` (20669) | kit_alerts_resolved_by_fkey | f | 20669 | 16495 | {7} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (resolved_by) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
