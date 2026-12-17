# Production constraint evidence — batch 049 (constraint ordinals 481–490)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 481 | 18365 | `public.social_posts` (18335) | social_posts_posted_date_consistency | c | 18335 | 0 | {7,6} | — | yes | no | no | yes | 0 | no | CHECK (status <> 'posted'::text OR posted_at IS NOT NULL) |
| 482 | 18356 | `public.social_posts` (18335) | social_posts_reach_check | c | 18335 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (reach >= 0) |
| 483 | 18361 | `public.social_posts` (18335) | social_posts_saves_check | c | 18335 | 0 | {14} | — | yes | no | no | yes | 0 | no | CHECK (saves >= 0) |
| 484 | 18360 | `public.social_posts` (18335) | social_posts_shares_check | c | 18335 | 0 | {13} | — | yes | no | no | yes | 0 | no | CHECK (shares >= 0) |
| 485 | 20841 | `public.social_posts` (18335) | social_posts_sponsor_id_fkey | f | 18335 | 17887 | {24} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (sponsor_id) REFERENCES private.club_records(id) ON DELETE SET NULL |
| 486 | 18354 | `public.social_posts` (18335) | social_posts_status_check | c | 18335 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['idea'::text, 'drafted'::text, 'approved'::text, 'posted'::text])) |
| 487 | 18351 | `public.social_posts` (18335) | social_posts_title_check | c | 18335 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(title)) >= 1 AND length(btrim(title)) <= 240) |
| 488 | 18375 | `public.social_posts` (18335) | social_posts_updated_by_fkey | f | 18335 | 16495 | {18} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 489 | 21142 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_business_check | c | 21133 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(business)) >= 2 AND char_length(btrim(business)) <= 160) |
| 490 | 21141 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_email_check | c | 21133 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(email)) >= 5 AND char_length(btrim(email)) <= 254) |

- All ten rows are validated and non-deferrable/non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
