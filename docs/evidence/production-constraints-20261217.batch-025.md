# Production constraint evidence — batch 025 (constraint ordinals 241–250)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 241–250.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 241 | 18180 | `private.treasurer_records` (18167) | treasurer_records_status_check | c | 18167 | 0 | {10} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'pending'::text, 'approved'::text, 'rejected'::text, 'queried'::text, 'published'::text, 'locked'::text])) |
| 242 | 18195 | `private.treasurer_records` (18167) | treasurer_records_submitted_by_fkey | f | 18167 | 16495 | {13} | {2} | yes | FOREIGN KEY (submitted_by) REFERENCES auth.users(id) |
| 243 | 18177 | `private.treasurer_records` (18167) | treasurer_records_title_check | c | 18167 | 0 | {3} | — | yes | CHECK (length(btrim(title)) >= 2 AND length(btrim(title)) <= 240) |
| 244 | 18190 | `private.treasurer_records` (18167) | treasurer_records_updated_by_fkey | f | 18167 | 16495 | {12} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 245 | 17643 | `private.user_profiles` (17637) | user_profiles_display_name_check | c | 17637 | 0 | {2} | — | yes | CHECK (length(btrim(display_name)) >= 1 AND length(btrim(display_name)) <= 120) |
| 246 | 17647 | `private.user_profiles` (17637) | user_profiles_pkey | p | 17637 | 0 | {1} | — | yes | PRIMARY KEY (user_id) |
| 247 | 17648 | `private.user_profiles` (17637) | user_profiles_user_id_fkey | f | 17637 | 16495 | {1} | {2} | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 248 | 21298 | `public.blog_articles` (21283) | blog_articles_author_name_check | c | 21283 | 0 | {9} | — | yes | CHECK (length(author_name) <= 120) |
| 249 | 21296 | `public.blog_articles` (21283) | blog_articles_body_check | c | 21283 | 0 | {5} | — | yes | CHECK (length(body) <= 100000) |
| 250 | 21388 | `public.blog_articles` (21283) | blog_articles_category_check | c | 21283 | 0 | {6} | — | yes | CHECK (category = ANY (ARRAY['match-reports'::text, 'club-news'::text, 'community'::text, 'the-journey'::text, 'partners-community'::text])) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
