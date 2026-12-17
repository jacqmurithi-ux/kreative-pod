# Production constraint evidence — batch 027 (constraint ordinals 261–270)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 261–270.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 261 | 21334 | `public.blog_site_content` (21318) | blog_site_content_created_by_fkey | f | 21318 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 262 | 21333 | `public.blog_site_content` (21318) | blog_site_content_pkey | p | 21318 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 263 | 21328 | `public.blog_site_content` (21318) | blog_site_content_title_check | c | 21318 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(title)) >= 2 AND length(btrim(title)) <= 180) |
| 264 | 21339 | `public.blog_site_content` (21318) | blog_site_content_updated_by_fkey | f | 21318 | 16495 | {10} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 265 | 21876 | `public.club_donations` (21864) | club_donations_amount_kes_check | c | 21864 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (amount_kes >= 1::numeric) |
| 266 | 21877 | `public.club_donations` (21864) | club_donations_currency_check | c | 21864 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (currency = 'KES'::text) |
| 267 | 21874 | `public.club_donations` (21864) | club_donations_donor_email_check | c | 21864 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(donor_email)) >= 5 AND length(btrim(donor_email)) <= 254) |
| 268 | 21873 | `public.club_donations` (21864) | club_donations_donor_name_check | c | 21864 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(donor_name)) >= 2 AND length(btrim(donor_name)) <= 160) |
| 269 | 21875 | `public.club_donations` (21864) | club_donations_donor_phone_check | c | 21864 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(donor_phone)) >= 7 AND length(btrim(donor_phone)) <= 32) |
| 270 | 21883 | `public.club_donations` (21864) | club_donations_pkey | p | 21864 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
