# Production constraint evidence — batch 034 (constraint ordinals 331–340)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 331–340.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 331 | 20622 | `public.kit_movements` (20614) | kit_movements_quantity_check | c | 20614 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (quantity > 0) |
| 332 | 20647 | `public.kit_movements` (20614) | kit_movements_recorded_by_fkey | f | 20614 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (recorded_by) REFERENCES auth.users(id) |
| 333 | 20637 | `public.kit_movements` (20614) | kit_movements_to_person_fkey | f | 20614 | 16495 | {6} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (to_person) REFERENCES auth.users(id) ON DELETE SET NULL |
| 334 | 22209 | `public.kp_categories` (22203) | kp_categories_name_check | c | 22203 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(name)) >= 2 AND char_length(btrim(name)) <= 80) |
| 335 | 22217 | `public.kp_categories` (22203) | kp_categories_parent_id_fkey | f | 22203 | 22203 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (parent_id) REFERENCES kp_categories(id) ON DELETE RESTRICT |
| 336 | 22214 | `public.kp_categories` (22203) | kp_categories_pkey | p | 22203 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 337 | 22210 | `public.kp_categories` (22203) | kp_categories_slug_check | c | 22203 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| 338 | 22216 | `public.kp_categories` (22203) | kp_categories_slug_key | u | 22203 | 0 | {4} | — | yes | no | no | yes | 0 | yes | UNIQUE (slug) |
| 339 | 22143 | `public.kp_creator_applications` (22122) | kp_creator_applications_applicant_user_id_fkey | f | 22122 | 16495 | {2} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (applicant_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 340 | 22142 | `public.kp_creator_applications` (22122) | kp_creator_applications_applicant_user_id_key | u | 22122 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (applicant_user_id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
