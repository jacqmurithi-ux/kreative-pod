# Production constraint evidence — batch 005 (constraint ordinals 41–50)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; this page contains ordinals 41–50.
- Retains exact constraint/relation OIDs, referenced relation OIDs, key attnums, flags and definitions.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 41 | 18249 | `private.club_financial_ledger` (18040) | club_financial_ledger_source_treasurer_record_id_fkey | f | 18040 | 18167 | {9} | {1} | yes | FOREIGN KEY (source_treasurer_record_id) REFERENCES private.treasurer_records(id) |
| 42 | 17927 | `private.club_record_audit` (17919) | club_record_audit_actor_user_id_fkey | f | 17919 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 43 | 17926 | `private.club_record_audit` (17919) | club_record_audit_pkey | p | 17919 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 44 | 17897 | `private.club_records` (17887) | club_records_approval_consistency | c | 17887 | 0 | {4,9,10} | — | yes | CHECK (publication_status = 'approved'::text AND approved_by IS NOT NULL AND approved_at IS NOT NULL OR publication_status <> 'approved'::text) |
| 45 | 17912 | `private.club_records` (17887) | club_records_approved_by_fkey | f | 17887 | 16495 | {9} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 46 | 17902 | `private.club_records` (17887) | club_records_created_by_fkey | f | 17887 | 16495 | {5} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 47 | 17895 | `private.club_records` (17887) | club_records_data_check | c | 17887 | 0 | {3} | — | yes | CHECK (jsonb_typeof(data) = 'object'::text) |
| 48 | 17901 | `private.club_records` (17887) | club_records_pkey | p | 17887 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 49 | 17896 | `private.club_records` (17887) | club_records_publication_status_check | c | 17887 | 0 | {4} | — | yes | CHECK (publication_status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 50 | 17894 | `private.club_records` (17887) | club_records_record_type_check | c | 17887 | 0 | {2} | — | yes | CHECK (record_type = ANY (ARRAY['player'::text, 'fixture'::text, 'news'::text, 'sponsor'::text, 'activity'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page is not a complete FK inventory. Referenced targets include `auth.users` and `private.treasurer_records`.
- OIDs are cluster-local; reconcile qualified identities and definitions with the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
