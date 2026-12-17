# Production constraint evidence — batch 048 (constraint ordinals 471–480)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 471 | 18352 | `public.social_posts` (18335) | social_posts_copy_text_check | c | 18335 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(copy_text) <= 10000) |
| 472 | 18370 | `public.social_posts` (18335) | social_posts_created_by_fkey | f | 18335 | 16495 | {17} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 473 | 20846 | `public.social_posts` (18335) | social_posts_fixture_id_fkey | f | 18335 | 17887 | {25} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (fixture_id) REFERENCES private.club_records(id) ON DELETE SET NULL |
| 474 | 18363 | `public.social_posts` (18335) | social_posts_followers_gained_check | c | 18335 | 0 | {16} | — | yes | no | no | yes | 0 | no | CHECK (followers_gained >= 0) |
| 475 | 18357 | `public.social_posts` (18335) | social_posts_impressions_check | c | 18335 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (impressions >= 0) |
| 476 | 18358 | `public.social_posts` (18335) | social_posts_likes_check | c | 18335 | 0 | {11} | — | yes | no | no | yes | 0 | no | CHECK (likes >= 0) |
| 477 | 18362 | `public.social_posts` (18335) | social_posts_link_clicks_check | c | 18335 | 0 | {15} | — | yes | no | no | yes | 0 | no | CHECK (link_clicks >= 0) |
| 478 | 18369 | `public.social_posts` (18335) | social_posts_pkey | p | 18335 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 479 | 20966 | `public.social_posts` (18335) | social_posts_post_type_check | c | 18335 | 0 | {23} | — | yes | no | no | yes | 0 | no | CHECK (post_type = ANY (ARRAY['match day'::text, 'result'::text, 'fixture'::text, 'player'::text, 'sponsor'::text, 'training'::text, 'community'::text, 'other'::text])) |
| 480 | 18355 | `public.social_posts` (18335) | social_posts_post_url_check | c | 18335 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (post_url IS NULL OR length(post_url) <= 2000) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
