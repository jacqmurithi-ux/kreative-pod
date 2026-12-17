# Production constraint evidence — batch 051 (constraint ordinals 501–510)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 501 | 21219 | `public.sponsor_mockups` (21207) | sponsor_mockups_file_size_check | c | 21207 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (file_size >= 1 AND file_size <= 10485760) |
| 502 | 21218 | `public.sponsor_mockups` (21207) | sponsor_mockups_mime_type_check | c | 21207 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (mime_type = ANY (ARRAY['image/png'::text, 'image/jpeg'::text, 'image/webp'::text])) |
| 503 | 21216 | `public.sponsor_mockups` (21207) | sponsor_mockups_package_key_check | c | 21207 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (package_key = ANY (ARRAY['kit'::text, 'match-day'::text, 'training'::text, 'website-social'::text, 'community'::text, 'custom'::text, 'match-poster'::text, 'recognition-banner'::text, 'proposal-cover'::text, 'thank-you'::text, 'equipment'::text, 'community-impact'::text])) |
| 504 | 21224 | `public.sponsor_mockups` (21207) | sponsor_mockups_pkey | p | 21207 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 505 | 21220 | `public.sponsor_mockups` (21207) | sponsor_mockups_status_check | c | 21207 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 506 | 21226 | `public.sponsor_mockups` (21207) | sponsor_mockups_storage_path_key | u | 21207 | 0 | {5} | — | yes | no | no | yes | 0 | yes | UNIQUE (storage_path) |
| 507 | 21215 | `public.sponsor_mockups` (21207) | sponsor_mockups_title_check | c | 21207 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(title)) >= 2 AND char_length(btrim(title)) <= 120) |
| 508 | 21232 | `public.sponsor_mockups` (21207) | sponsor_mockups_updated_by_fkey | f | 21207 | 16495 | {10} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 509 | 21260 | `public.sponsor_page_content` (21251) | sponsor_page_content_pkey | p | 21251 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (singleton) |
| 510 | 21256 | `public.sponsor_page_content` (21251) | sponsor_page_content_singleton_check | c | 21251 | 0 | {1} | — | yes | no | no | yes | 0 | no | CHECK (singleton) |

- All ten rows are validated and non-deferrable/non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
