# Production default privileges and sequence evidence — batch 06 (2026-12-15)

Status: PARTIAL READ-ONLY CAPTURE. No production writes.

Project: `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.0.003 previously verified.

## Default privileges

The captured pg_default_acl entries are creator- and schema-specific. Important distinction: these are defaults for future objects, not grants on already-existing objects.

### postgres-created objects
- public sequences (`S`): postgres, anon, authenticated and service_role each have SELECT, UPDATE and USAGE.
- public functions (`f`): postgres, anon, authenticated and service_role each have EXECUTE.
- public tables (`r`): postgres, anon, authenticated and service_role each have DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE and UPDATE.
- storage sequences/functions/tables have the same broad role pattern in this catalogue result.

### supabase_admin-created objects
- cron and extensions: default privileges grant postgres the full corresponding object privileges with grant option.
- graphql and graphql_public: postgres, anon, authenticated and service_role receive broad sequence/function/table privileges without grant option.
- public: same broad role pattern for sequences/functions/tables.
- realtime: postgres and dashboard_user entries; postgres has grant options on selected table privileges.
 
### supabase_auth_admin-created objects
- auth sequences/functions/tables: postgres and dashboard_user receive the listed privileges, without grant option.

The complete row-level ACL JSON was returned by the catalogue query in this run; this summary intentionally does not claim defaults for creators or schemas absent from the returned rows. The capture query enumerated all pg_default_acl rows, grouped by creator, schema and object class.

## Marketplace sequence review

A first broad sequence query failed because it assumed all sequences owned a column named `id`; that assumption was incorrect and the query was discarded.

A corrected, narrowly scoped catalogue query then searched for:
- sequences named `kp_%` in public/private; and
- sequences with ownership dependencies on `kp_%` relations in public/private.

Result: no rows.

This establishes that the scoped query found no marketplace-named sequences and no sequences owned by the scoped marketplace relations. It does not establish that the wider database contains no sequences, nor does it replace a complete sequence ACL/effective-privilege inventory.

## Still outstanding
- Effective privileges for marketplace sequences (none were returned in the scoped sequence result; broader relevant sequence references still need review).
- Complete dependency manifest for marketplace relations, columns, functions, triggers, policies, types and external dependencies.
- Exact relation, index, constraint, RLS policy and trigger export.
- Full sanitized reconstructable baseline and SHA-256 manifest.

No candidate SQL changes, no production writes, no administrator provisioning, no merge or deployment.
