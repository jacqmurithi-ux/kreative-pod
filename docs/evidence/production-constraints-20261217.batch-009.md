# Production constraint evidence — batch 009 (constraint ordinals 81–90)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 81–90.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 81 | 17682 | `private.platform_admins` (17677) | platform_admin_lifecycle | c | 17677 | 0 | {2,5} | — | yes | CHECK (active AND disabled_at IS NULL OR NOT active AND disabled_at IS NOT NULL) |
| 82 | 17690 | `private.platform_admins` (17677) | platform_admins_created_by_fkey | f | 17677 | 16495 | {4} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 83 | 17695 | `private.platform_admins` (17677) | platform_admins_disabled_by_fkey | f | 17677 | 16495 | {6} | {2} | yes | FOREIGN KEY (disabled_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 84 | 17684 | `private.platform_admins` (17677) | platform_admins_pkey | p | 17677 | 0 | {1} | — | yes | PRIMARY KEY (user_id) |
| 85 | 17685 | `private.platform_admins` (17677) | platform_admins_user_id_fkey | f | 17677 | 16495 | {1} | {2} | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 86 | 17708 | `private.role_assignments` (17700) | role_assignment_lifecycle | c | 17700 | 0 | {4,8} | — | yes | CHECK (active AND revoked_at IS NULL OR NOT active AND revoked_at IS NOT NULL) |
| 87 | 17718 | `private.role_assignments` (17700) | role_assignments_assigned_by_fkey | f | 17700 | 16495 | {5} | {2} | yes | FOREIGN KEY (assigned_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 88 | 17712 | `private.role_assignments` (17700) | role_assignments_pkey | p | 17700 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 89 | 17707 | `private.role_assignments` (17700) | role_assignments_reason_check | c | 17700 | 0 | {9} | — | yes | CHECK (reason IS NULL OR length(reason) <= 1000) |
| 90 | 17723 | `private.role_assignments` (17700) | role_assignments_revoked_by_fkey | f | 17700 | 16495 | {7} | {2} | yes | FOREIGN KEY (revoked_by) REFERENCES auth.users(id) ON DELETE SET NULL |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page is not a complete constraint inventory.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
