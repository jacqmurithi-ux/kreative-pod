# Production constraint evidence — batch 021 (constraint ordinals 201–210)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 201–210.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 201 | 19430 | `private.sponsor_user_links` (19408) | sponsor_user_links_linked_by_fkey | f | 19408 | 16495 | {5} | {2} | yes | FOREIGN KEY (linked_by) REFERENCES auth.users(id) |
| 202 | 19419 | `private.sponsor_user_links` (19408) | sponsor_user_links_pkey | p | 19408 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 203 | 19414 | `private.sponsor_user_links` (19408) | sponsor_user_links_reason_check | c | 19408 | 0 | {9} | — | yes | CHECK (length(btrim(reason)) >= 3 AND length(btrim(reason)) <= 1000) |
| 204 | 19425 | `private.sponsor_user_links` (19408) | sponsor_user_links_sponsor_record_id_fkey | f | 19408 | 17887 | {3} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE RESTRICT |
| 205 | 19415 | `private.sponsor_user_links` (19408) | sponsor_user_links_unlink_consistency | c | 19408 | 0 | {4,8,7} | — | yes | CHECK (active AND unlinked_at IS NULL AND unlinked_by IS NULL OR NOT active AND unlinked_at IS NOT NULL AND unlinked_by IS NOT NULL) |
| 206 | 19435 | `private.sponsor_user_links` (19408) | sponsor_user_links_unlinked_by_fkey | f | 19408 | 16495 | {7} | {2} | yes | FOREIGN KEY (unlinked_by) REFERENCES auth.users(id) |
| 207 | 19420 | `private.sponsor_user_links` (19408) | sponsor_user_links_user_id_fkey | f | 19408 | 16495 | {2} | {2} | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 208 | 18845 | `private.sponsor_workspace_audit` (18837) | sponsor_workspace_audit_actor_user_id_fkey | f | 18837 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 209 | 18844 | `private.sponsor_workspace_audit` (18837) | sponsor_workspace_audit_pkey | p | 18837 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 210 | 17987 | `private.tm_record_audit` (17974) | tm_record_audit_actor_user_id_fkey | f | 17974 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
