# Production constraint evidence — batch 008 (constraint ordinals 71–80)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 71–80.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 71 | 22303 | `private.kp_inventory_events` (22293) | kp_inventory_events_variant_id_fkey | f | 22293 | 22256 | {2} | {1} | yes | FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT |
| 72 | 22117 | `private.kp_marketplace_admins` (22102) | kp_marketplace_admins_created_by_fkey | f | 22102 | 16495 | {5} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 73 | 22111 | `private.kp_marketplace_admins` (22102) | kp_marketplace_admins_pkey | p | 22102 | 0 | {1} | — | yes | PRIMARY KEY (user_id) |
| 74 | 22107 | `private.kp_marketplace_admins` (22102) | kp_marketplace_admins_role_check | c | 22102 | 0 | {2} | — | yes | CHECK (role = ANY (ARRAY['operations'::text, 'finance'::text, 'moderator'::text, 'superadmin'::text])) |
| 75 | 22112 | `private.kp_marketplace_admins` (22102) | kp_marketplace_admins_user_id_fkey | f | 22102 | 16495 | {1} | {2} | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 76 | 22184 | `private.kp_marketplace_audit` (22174) | kp_marketplace_audit_actor_user_id_fkey | f | 22174 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 77 | 22183 | `private.kp_marketplace_audit` (22174) | kp_marketplace_audit_pkey | p | 22174 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 78 | 18439 | `private.media_record_audit` (18427) | media_record_audit_actor_user_id_fkey | f | 18427 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 79 | 18438 | `private.media_record_audit` (18427) | media_record_audit_pkey | p | 18427 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 80 | 18434 | `private.media_record_audit` (18427) | media_record_audit_record_type_check | c | 18427 | 0 | {4} | — | yes | CHECK (record_type = ANY (ARRAY['social_post'::text, 'fan_gallery'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page confirms that the marketplace admin relation is `private.kp_marketplace_admins` (OID 22102), not a public-schema relation.
- OIDs are cluster-local; reconcile qualified identities and exact definitions with the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
