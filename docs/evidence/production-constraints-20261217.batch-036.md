# Production constraint evidence — batch 036 (constraint ordinals 351–360)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 351–360.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 351 | 22091 | `public.kp_creator_members` (22079) | kp_creator_members_creator_id_fkey | f | 22079 | 22063 | {1} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT |
| 352 | 22085 | `public.kp_creator_members` (22079) | kp_creator_members_membership_role_check | c | 22079 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (membership_role = ANY (ARRAY['owner'::text, 'manager'::text, 'fulfilment'::text])) |
| 353 | 22090 | `public.kp_creator_members` (22079) | kp_creator_members_pkey | p | 22079 | 0 | {1,2} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (creator_id, user_id) |
| 354 | 22086 | `public.kp_creator_members` (22079) | kp_creator_members_status_check | c | 22079 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['invited'::text, 'active'::text, 'suspended'::text])) |
| 355 | 22096 | `public.kp_creator_members` (22079) | kp_creator_members_user_id_fkey | f | 22079 | 16495 | {2} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 356 | 22071 | `public.kp_creators` (22063) | kp_creators_display_name_check | c | 22063 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 120) |
| 357 | 22076 | `public.kp_creators` (22063) | kp_creators_pkey | p | 22063 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 358 | 22070 | `public.kp_creators` (22063) | kp_creators_slug_check | c | 22063 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| 359 | 22078 | `public.kp_creators` (22063) | kp_creators_slug_key | u | 22063 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (slug) |
| 360 | 22072 | `public.kp_creators` (22063) | kp_creators_status_check | c | 22063 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'closed'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
