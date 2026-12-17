# Production constraint evidence — batch 022 (constraint ordinals 211–220)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 211–220.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 211 | 17982 | `private.tm_record_audit` (17974) | tm_record_audit_new_data_check | c | 17974 | 0 | {7} | — | yes | CHECK (jsonb_typeof(new_data) = 'object'::text) |
| 212 | 17981 | `private.tm_record_audit` (17974) | tm_record_audit_old_data_check | c | 17974 | 0 | {6} | — | yes | CHECK (jsonb_typeof(old_data) = 'object'::text) |
| 213 | 17986 | `private.tm_record_audit` (17974) | tm_record_audit_pkey | p | 17974 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 214 | 17966 | `private.tm_records` (17941) | tm_records_approved_by_fkey | f | 17941 | 16495 | {9} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 215 | 17951 | `private.tm_records` (17941) | tm_records_check | c | 17941 | 0 | {4,9,10} | — | yes | CHECK (publication_status = 'approved'::text AND approved_by IS NOT NULL AND approved_at IS NOT NULL OR publication_status <> 'approved'::text) |
| 216 | 17956 | `private.tm_records` (17941) | tm_records_created_by_fkey | f | 17941 | 16495 | {5} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 217 | 17949 | `private.tm_records` (17941) | tm_records_data_check | c | 17941 | 0 | {3} | — | yes | CHECK (jsonb_typeof(data) = 'object'::text) |
| 218 | 17955 | `private.tm_records` (17941) | tm_records_pkey | p | 17941 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 219 | 17950 | `private.tm_records` (17941) | tm_records_publication_status_check | c | 17941 | 0 | {4} | — | yes | CHECK (publication_status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 220 | 17948 | `private.tm_records` (17941) | tm_records_section_key_check | c | 17941 | 0 | {2} | — | yes | CHECK (section_key = ANY (ARRAY['squad_admin'::text, 'match_day'::text, 'transport_logistics'::text, 'team_sheet_report'::text, 'discipline_welfare'::text, 'communication'::text, 'training_coordination'::text, 'reporting'::text])) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
