# Production constraint evidence — batch 029 (constraint ordinals 281–290)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 281–290.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 281 | 21090 | `public.club_news` (21070) | club_news_updated_by_fkey | f | 21070 | 16495 | {7} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 282 | 18401 | `public.fan_gallery` (18387) | fan_gallery_alt_text_check | c | 18387 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(alt_text)) >= 5 AND length(btrim(alt_text)) <= 300) |
| 283 | 18403 | `public.fan_gallery` (18387) | fan_gallery_approval_consent | c | 18387 | 0 | {8,9,10,11,16,17} | — | yes | no | no | yes | 0 | no | CHECK (status <> 'approved'::text OR consent_confirmed AND (NOT identifiable_children OR child_consent_confirmed) AND approved_by IS NOT NULL AND approved_at IS NOT NULL) |
| 284 | 18420 | `public.fan_gallery` (18387) | fan_gallery_approved_by_fkey | f | 18387 | 16495 | {16} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 285 | 18399 | `public.fan_gallery` (18387) | fan_gallery_caption_check | c | 18387 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (caption IS NULL OR length(caption) <= 1000) |
| 286 | 18410 | `public.fan_gallery` (18387) | fan_gallery_created_by_fkey | f | 18387 | 16495 | {12} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 287 | 18400 | `public.fan_gallery` (18387) | fan_gallery_fixture_url_check | c | 18387 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (fixture_url IS NULL OR length(fixture_url) <= 2000) |
| 288 | 18398 | `public.fan_gallery` (18387) | fan_gallery_image_path_check | c | 18387 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(image_path) <= 1000) |
| 289 | 18409 | `public.fan_gallery` (18387) | fan_gallery_image_path_key | u | 18387 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (image_path) |
| 290 | 18407 | `public.fan_gallery` (18387) | fan_gallery_pkey | p | 18387 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
