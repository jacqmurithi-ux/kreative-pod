# Production constraint evidence — batch 002 (constraint ordinals 11–20)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; this page contains ordinals 11–20 in schema/relation/name/OID order.
- Retained exact constraint OID, relation identity and OID, type, local/referenced relation OIDs, key attnums, validation/deferral flags, and catalog-rendered definition.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable/deferred | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|---|
| 11 | 17746 | `private.audit_events` (17732) | audit_events_actor_user_id_fkey | f | 17732 | 16495 | {2} | {2} | yes | no/no | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 12 | 17740 | `private.audit_events` (17732) | audit_events_new_value_check | c | 17732 | 0 | {6} | — | yes | no/no | CHECK (jsonb_typeof(new_value) = 'object'::text) |
| 13 | 17739 | `private.audit_events` (17732) | audit_events_old_value_check | c | 17732 | 0 | {5} | — | yes | no/no | CHECK (jsonb_typeof(old_value) = 'object'::text) |
| 14 | 17745 | `private.audit_events` (17732) | audit_events_pkey | p | 17732 | 0 | {1} | — | yes | no/no | PRIMARY KEY (id) |
| 15 | 17741 | `private.audit_events` (17732) | audit_events_reason_check | c | 17732 | 0 | {7} | — | yes | no/no | CHECK (reason IS NULL OR length(reason) <= 1000) |
| 16 | 17751 | `private.audit_events` (17732) | audit_events_target_user_id_fkey | f | 17732 | 16495 | {3} | {2} | yes | no/no | FOREIGN KEY (target_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 17 | 18083 | `private.club_financial_audit` (18070) | club_financial_audit_actor_user_id_fkey | f | 18070 | 16495 | {2} | {2} | yes | no/no | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 18 | 18088 | `private.club_financial_audit` (18070) | club_financial_audit_expense_id_fkey | f | 18070 | 18005 | {3} | {1} | yes | no/no | FOREIGN KEY (expense_id) REFERENCES private.club_financial_expenses(id) ON DELETE SET NULL |
| 19 | 18078 | `private.club_financial_audit` (18070) | club_financial_audit_new_data_check | c | 18070 | 0 | {6} | — | yes | no/no | CHECK (jsonb_typeof(new_data) = 'object'::text) |
| 20 | 18077 | `private.club_financial_audit` (18070) | club_financial_audit_old_data_check | c | 18070 | 0 | {5} | — | yes | no/no | CHECK (jsonb_typeof(old_data) = 'object'::text) |

- All ten rows: `convalidated=true`, `condeferrable=false`, `condeferred=false`, `conislocal=true`, `coninhcount=0`.
- FK/PK rows have `connoinherit=true`; CHECK rows have `connoinherit=false`.
- This is not the full FK inventory: referenced OIDs include `auth.users` and another private relation. Continue bounded pages, then separately enumerate reverse references to and from relations outside public/private.
- OIDs are cluster-local. Reconcile qualified names, signatures and definitions with the protected PostgreSQL 17.11 schema-only export; do not assume OIDs survive restore.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
