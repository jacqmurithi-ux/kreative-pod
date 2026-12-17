# Production constraint evidence — batch 028 (constraint ordinals 271–280)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 271–280.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 271 | 21879 | `public.club_donations` (21864) | club_donations_provider_check | c | 21864 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (provider = 'paystack'::text) |
| 272 | 21885 | `public.club_donations` (21864) | club_donations_reference_key | u | 21864 | 0 | {7} | — | yes | no | no | yes | 0 | yes | UNIQUE (reference) |
| 273 | 21878 | `public.club_donations` (21864) | club_donations_status_check | c | 21864 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['initialized'::text, 'success'::text, 'failed'::text])) |
| 274 | 21078 | `public.club_news` (21070) | club_news_body_check | c | 21070 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(body)) >= 3 AND length(btrim(body)) <= 5000) |
| 275 | 21080 | `public.club_news` (21070) | club_news_check | c | 21070 | 0 | {4,5} | — | yes | no | no | yes | 0 | no | CHECK (status = 'published'::text AND published_at IS NOT NULL OR status = 'draft'::text AND published_at IS NULL) |
| 276 | 21085 | `public.club_news` (21070) | club_news_created_by_fkey | f | 21070 | 16495 | {6} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 277 | 21084 | `public.club_news` (21070) | club_news_pkey | p | 21070 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 278 | 21102 | `public.club_news` (21070) | club_news_poster_path_length | c | 21070 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (poster_path IS NULL OR length(poster_path) <= 500) |
| 279 | 21079 | `public.club_news` (21070) | club_news_status_check | c | 21070 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['draft'::text, 'published'::text])) |
| 280 | 21077 | `public.club_news` (21070) | club_news_title_check | c | 21070 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(title)) >= 3 AND length(btrim(title)) <= 180) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
