# Production constraint evidence — batch 001 (constraint ordinals 1–10)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Scope: constraints attached to relations in `public` and `private`; includes foreign keys whose referenced relation may be outside those schemas.
- Deterministic page order: schema, relation name, constraint name, constraint OID.
- Catalog count at capture: 517 constraints. This is page 1 only.
- Retained constraint/relation OIDs, exact name, type, local/referenced relation OIDs, key attnums, validation/deferral/inheritance flags and reconstructed definition.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable/deferred | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|---|
| 1 | 17672 | `private.account_access` (17653) | account_access_decided_by_fkey | f | 17653 | 16495 | {5} | {2} | yes | no/no | FOREIGN KEY (decided_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 2 | 17662 | `private.account_access` (17653) | account_access_decision_consistency | c | 17653 | 0 | {2,4,5} | — | yes | no/no | CHECK (status = 'pending'::text AND decided_at IS NULL AND decided_by IS NULL OR status <> 'pending'::text AND decided_at IS NOT NULL) |
| 3 | 17661 | `private.account_access` (17653) | account_access_decision_reason_check | c | 17653 | 0 | {6} | — | yes | no/no | CHECK (decision_reason IS NULL OR length(decision_reason) <= 1000) |
| 4 | 17666 | `private.account_access` (17653) | account_access_pkey | p | 17653 | 0 | {1} | — | yes | no/no | PRIMARY KEY (user_id) |
| 5 | 17660 | `private.account_access` (17653) | account_access_status_check | c | 17653 | 0 | {2} | — | yes | no/no | CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'suspended'::text, 'revoked'::text])) |
| 6 | 17667 | `private.account_access` (17653) | account_access_user_id_fkey | f | 17653 | 16495 | {1} | {2} | yes | no/no | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 7 | 21113 | `private.analytics_events` (21109) | analytics_events_event_type_check | c | 21109 | 0 | {2} | — | yes | no/no | CHECK (event_type = ANY (ARRAY['install'::text, 'install_prompt_shown'::text, 'install_prompt_accepted'::text, 'app_open'::text])) |
| 8 | 21118 | `private.analytics_events` (21109) | analytics_events_pkey | p | 21109 | 0 | {1} | — | yes | no/no | PRIMARY KEY (id) |
| 9 | 21114 | `private.analytics_events` (21109) | analytics_events_source_check | c | 21109 | 0 | {4} | — | yes | no/no | CHECK (source = ANY (ARRAY['home'::text, 'app'::text, 'unknown'::text])) |
| 10 | 17738 | `private.audit_events` (17732) | audit_events_action_key_check | c | 17732 | 0 | {4} | — | yes | no/no | CHECK (length(btrim(action_key)) >= 1 AND length(btrim(action_key)) <= 100) |

- Flags not separately shown in table: all ten rows had `conislocal=true`, `coninhcount=0`; `connoinherit=true` for FK/PK rows and false for CHECK rows.
- No constraint definition is inferred; each definition is the result of `pg_get_constraintdef(oid,true)`.
- Reconcile all pages against the protected PostgreSQL 17.11 schema-only export. OIDs are cluster-local and may change on restore; compare exact qualified relation/constraint identities and definitions as well as OIDs.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
