# Production constraint evidence — batch 046 (constraint ordinals 451–460)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 451 | 20897 | `public.social_followers` (20887) | social_followers_new_followers_check | c | 20887 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (new_followers >= 0) |
| 452 | 20901 | `public.social_followers` (20887) | social_followers_pkey | p | 20887 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 453 | 20894 | `public.social_followers` (20887) | social_followers_platform_check | c | 20887 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (platform = ANY (ARRAY['Facebook'::text, 'Instagram'::text, 'TikTok'::text, 'X'::text, 'YouTube'::text, 'WhatsApp channel'::text, 'WhatsApp Channel'::text, 'Other'::text])) |
| 454 | 20903 | `public.social_followers` (20887) | social_followers_platform_month_key | u | 20887 | 0 | {2,3} | — | yes | no | no | yes | 0 | yes | UNIQUE (platform, month) |
| 455 | 20904 | `public.social_followers` (20887) | social_followers_updated_by_fkey | f | 20887 | 16495 | {7} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 456 | 20869 | `public.social_post_stats` (20853) | social_post_stats_comments_check | c | 20853 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (comments >= 0) |
| 457 | 20868 | `public.social_post_stats` (20853) | social_post_stats_likes_check | c | 20853 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (likes >= 0) |
| 458 | 20872 | `public.social_post_stats` (20853) | social_post_stats_link_clicks_check | c | 20853 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (link_clicks >= 0) |
| 459 | 20874 | `public.social_post_stats` (20853) | social_post_stats_pkey | p | 20853 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 460 | 20877 | `public.social_post_stats` (20853) | social_post_stats_post_id_fkey | f | 20853 | 18335 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (post_id) REFERENCES social_posts(id) ON DELETE CASCADE |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
