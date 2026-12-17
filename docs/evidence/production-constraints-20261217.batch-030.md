# Production constraint evidence — batch 030 (constraint ordinals 291–300)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 291–300.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 291 | 18402 | `public.fan_gallery` (18387) | fan_gallery_status_check | c | 18387 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text])) |
| 292 | 18415 | `public.fan_gallery` (18387) | fan_gallery_updated_by_fkey | f | 18387 | 16495 | {13} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 293 | 20604 | `public.first_aid_items` (20594) | first_aid_items_current_qty_check | c | 20594 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (current_qty >= 0) |
| 294 | 20602 | `public.first_aid_items` (20594) | first_aid_items_item_name_check | c | 20594 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(TRIM(BOTH FROM item_name)) > 0) |
| 295 | 20609 | `public.first_aid_items` (20594) | first_aid_items_kit_item_id_fkey | f | 20594 | 20559 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (kit_item_id) REFERENCES kit_items(id) ON DELETE CASCADE |
| 296 | 20608 | `public.first_aid_items` (20594) | first_aid_items_pkey | p | 20594 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 297 | 20603 | `public.first_aid_items` (20594) | first_aid_items_required_qty_check | c | 20594 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (required_qty >= 0) |
| 298 | 18475 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_alt_text_check | c | 18465 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(alt_text)) >= 5 AND length(btrim(alt_text)) <= 300) |
| 299 | 18473 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_caption_check | c | 18465 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(caption)) >= 1 AND length(btrim(caption)) <= 180) |
| 300 | 18483 | `public.homepage_hero_slides` (18465) | homepage_hero_slides_created_by_fkey | f | 18465 | 16495 | {8} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
