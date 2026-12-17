# Production constraint evidence — batch 047 (constraint ordinals 461–470)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 461 | 20876 | `public.social_post_stats` (20853) | social_post_stats_post_id_key | u | 20853 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (post_id) |
| 462 | 20867 | `public.social_post_stats` (20853) | social_post_stats_reach_check | c | 20853 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (reach >= 0) |
| 463 | 20871 | `public.social_post_stats` (20853) | social_post_stats_saves_check | c | 20853 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (saves >= 0) |
| 464 | 20870 | `public.social_post_stats` (20853) | social_post_stats_shares_check | c | 20853 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (shares >= 0) |
| 465 | 20882 | `public.social_post_stats` (20853) | social_post_stats_updated_by_fkey | f | 20853 | 16495 | {12} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 466 | 20866 | `public.social_post_stats` (20853) | social_post_stats_views_check | c | 20853 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (views >= 0) |
| 467 | 18364 | `public.social_posts` (18335) | social_posts_approval_consistency | c | 18335 | 0 | {7,21,22} | — | yes | no | no | yes | 0 | no | CHECK ((status = ANY (ARRAY['approved'::text, 'posted'::text])) AND approved_by IS NOT NULL AND approved_at IS NOT NULL OR (status = ANY (ARRAY['idea'::text, 'drafted'::text]))) |
| 468 | 18380 | `public.social_posts` (18335) | social_posts_approved_by_fkey | f | 18335 | 16495 | {21} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 469 | 20965 | `public.social_posts` (18335) | social_posts_channel_check | c | 18335 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (channel = ANY (ARRAY['Facebook'::text, 'Instagram'::text, 'TikTok'::text, 'X'::text, 'YouTube'::text, 'WhatsApp channel'::text, 'WhatsApp Channel'::text, 'Other'::text])) |
| 470 | 18359 | `public.social_posts` (18335) | social_posts_comments_check | c | 18335 | 0 | {12} | — | yes | no | no | yes | 0 | no | CHECK (comments >= 0) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
