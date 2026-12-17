# Live constraint catalog recovery — batch 001 (records 001–010)

Date: 2026-12-17
Project ref: owvvimydkjsjlrmnzvdi
Engine: PostgreSQL 17.11
Scope: schemas `public` and `private`
Ordering: `constraint_schema, constraint_oid`
Extraction: direct read-only query against `pg_constraint`, joined to `pg_namespace`; definitions via `pg_get_constraintdef(oid, true)`.
Batch window: LIMIT 10 OFFSET 0.

This is a live catalog recovery batch, not a pg_dump and not a checksum-verified protected export. OIDs are the live values observed at extraction time.

| # | Constraint OID | Schema | Constraint | Type | Relation OID / name | Referenced relation OID / name | Supporting index OID / name | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|---|---|---|---|---|---|---|---|---:|---|---|
| 001 | 17643 | private | user_profiles_display_name_check | c | 17637 / private.user_profiles | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (length(btrim(display_name)) >= 1 AND length(btrim(display_name)) <= 120) |
| 002 | 17647 | private | user_profiles_pkey | p | 17637 / private.user_profiles | 0 / — | 17646 / private.user_profiles_pkey | true | false | false | true | 0 | true | PRIMARY KEY (user_id) |
| 003 | 17648 | private | user_profiles_user_id_fkey | f | 17637 / private.user_profiles | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 004 | 17660 | private | account_access_status_check | c | 17653 / private.account_access | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'suspended'::text, 'revoked'::text])) |
| 005 | 17661 | private | account_access_decision_reason_check | c | 17653 / private.account_access | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (decision_reason IS NULL OR length(decision_reason) <= 1000) |
| 006 | 17662 | private | account_access_decision_consistency | c | 17653 / private.account_access | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (status = 'pending'::text AND decided_at IS NULL AND decided_by IS NULL OR status <> 'pending'::text AND decided_at IS NOT NULL) |
| 007 | 17666 | private | account_access_pkey | p | 17653 / private.account_access | 0 / — | 17665 / private.account_access_pkey | true | false | false | true | 0 | true | PRIMARY KEY (user_id) |
| 008 | 17667 | private | account_access_user_id_fkey | f | 17653 / private.account_access | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 009 | 17672 | private | account_access_decided_by_fkey | f | 17653 / private.account_access | 16495 / auth.users | 16500 / auth.users_pkey | true | false | false | true | 0 | true | FOREIGN KEY (decided_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 010 | 17682 | private | platform_admin_lifecycle | c | 17677 / private.platform_admins | 0 / — | 0 / — | true | false | false | true | 0 | false | CHECK (active AND disabled_at IS NULL OR NOT active AND disabled_at IS NOT NULL) |

## Verification
- SQL result returned 10 rows for the stated ordered window.
- Independent GitHub fetch is required after commit and must match this complete batch.
- No advancement to records 011–020 until the independent fetch succeeds.
- No production writes, schema changes, grants, or revokes.
- PR #1 remains Draft; release remains NO-GO.
