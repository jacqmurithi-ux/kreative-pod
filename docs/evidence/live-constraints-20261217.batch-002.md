# Live constraint catalog recovery — batch 002 (records 011–020)

Date: 2026-12-17
Project ref: owvvimydkjsjlrmnzvdi
Engine: PostgreSQL 17.11
Scope: schemas `public` and `private`
Ordering: `constraint_schema, constraint_oid`
Extraction: direct read-only query against `pg_constraint`, joined to `pg_namespace`; definitions via `pg_get_constraintdef(oid, true)`.
Batch window: LIMIT 10 OFFSET 10.

This is a live catalog recovery batch, not a pg_dump and not a checksum-verified protected export. OIDs are the live values observed at extraction time.

| # | Constraint OID | Schema | Constraint | Type | Relation OID / name | Referenced relation OID / name | Supporting index OID / name | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|---|---|---|---|---|---|---|---|---:|---|---|
| 011 | 17684 | private | platform_admins_pkey | p | 17677 / private.platform_admins | 0 / — | 17683 / private.platform_admins_pkey | true | false | false | true | 0 | true | PRIMARY KEY (user_id) |
| 012 | 17685 | private | platform_admins_user_id_fkey | f | 17677 / private.platform_admins | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 013 | 17690 | private | platform_admins_created_by_fkey | f | 17677 / private.platform_admins | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 014 | 17695 | private | platform_admins_disabled_by_fkey | f | 17677 / private.platform_admins | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (disabled_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 015 | 17707 | private | role_assignments_reason_check | c | 17700 / private.role_assignments | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (reason IS NULL OR length(reason) <= 1000) |
| 016 | 17708 | private | role_assignment_lifecycle | c | 17700 / private.role_assignments | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (active AND revoked_at IS NULL OR NOT active AND revoked_at IS NOT NULL) |
| 017 | 17712 | private | role_assignments_pkey | p | 17700 / private.role_assignments | 0 / — | 17711 / private.role_assignments_pkey | true | false | false | true | 0 | true | PRIMARY KEY (id) |
| 018 | 17713 | private | role_assignments_user_id_fkey | f | 17700 / private.role_assignments | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 019 | 17718 | private | role_assignments_assigned_by_fkey | f | 17700 / private.role_assignments | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (assigned_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 020 | 17723 | private | role_assignments_revoked_by_fkey | f | 17700 / private.role_assignments | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (revoked_by) REFERENCES auth.users(id) ON DELETE SET NULL |

## Verification
- SQL result returned 10 rows for the stated ordered window.
- Independent GitHub fetch is required after commit and must match this complete batch.
- No advancement to records 021–030 until the independent fetch succeeds.
- No production writes, schema changes, grants, or revokes.
- PR #1 remains Draft; release remains NO-GO.
