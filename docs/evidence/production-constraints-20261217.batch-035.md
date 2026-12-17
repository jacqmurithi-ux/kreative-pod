# Production constraint evidence — batch 035 (constraint ordinals 341–350)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 341–350.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 341 | 22132 | `public.kp_creator_applications` (22122) | kp_creator_applications_bio_check | c | 22122 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(bio)) >= 20 AND char_length(btrim(bio)) <= 1200) |
| 342 | 22130 | `public.kp_creator_applications` (22122) | kp_creator_applications_business_name_check | c | 22122 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (business_name IS NULL OR char_length(btrim(business_name)) <= 120) |
| 343 | 22131 | `public.kp_creator_applications` (22122) | kp_creator_applications_category_check | c | 22122 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(category)) >= 2 AND char_length(btrim(category)) <= 80) |
| 344 | 22136 | `public.kp_creator_applications` (22122) | kp_creator_applications_check | c | 22122 | 0 | {9,10,11} | — | yes | no | no | yes | 0 | no | CHECK (status = 'submitted'::text AND reviewer_user_id IS NULL AND reviewed_at IS NULL OR (status = ANY (ARRAY['under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) AND reviewer_user_id IS NOT NULL AND reviewed_at IS NOT NULL) |
| 345 | 22129 | `public.kp_creator_applications` (22122) | kp_creator_applications_display_name_check | c | 22122 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 100) |
| 346 | 22134 | `public.kp_creator_applications` (22122) | kp_creator_applications_location_label_check | c | 22122 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (location_label IS NULL OR char_length(btrim(location_label)) <= 120) |
| 347 | 22140 | `public.kp_creator_applications` (22122) | kp_creator_applications_pkey | p | 22122 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 348 | 22133 | `public.kp_creator_applications` (22122) | kp_creator_applications_public_link_check | c | 22122 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (public_link IS NULL OR char_length(public_link) <= 500) |
| 349 | 22148 | `public.kp_creator_applications` (22122) | kp_creator_applications_reviewer_user_id_fkey | f | 22122 | 16495 | {10} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 350 | 22135 | `public.kp_creator_applications` (22122) | kp_creator_applications_status_check | c | 22122 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
