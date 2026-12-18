# Production schema baseline inspection — 2026-12-18

## Scope and safety boundary

This inspection used read-only Supabase project metadata and SQL catalogue queries. No production DDL, DML, migration, backup restore, or project configuration was changed. The Union test project was not modified. PR #10 remains Draft.

Projects:
- Production: `owvvimydkjsjlrmnzvdi` (Timau Union FC), PostgreSQL `17.11.0.003`, region `eu-west-1`.
- Rehearsal: `puuuzzdlkwhflqkrffhn` (Union test), PostgreSQL `17.12.0.010`, region `eu-central-1`.

## Read-only catalogue comparison

Production `public` + `private`:
- 87 relations across table/partitioned-table/view/materialized-view/sequence kinds (prior detailed inventory resolves to 77 tables, 1 view, 9 sequences).
- 166 routines.
- 92 RLS policies.
- 34 non-internal triggers.
- 7 installed extensions.

Union test `public` + `private`:
- 0 relations.
- 0 routines.
- 0 RLS policies.
- 0 non-internal triggers.
- 5 installed extensions.
- No recorded Supabase application migrations.

Installed extension comparison:
- Both: `pg_stat_statements 1.11`, `pgcrypto 1.3`, `plpgsql 1.0`, `uuid-ossp 1.1`.
- Production only: `pg_cron 1.6.4`, `pg_net 0.20.4`.
- Vault differs: production `supabase_vault 0.3.1`; test `supabase_vault 0.3.2`.

The two projects are not an exact baseline match. The PostgreSQL minor version differs, and the production extension set/version differs.

## Decision

**Baseline import is blocked.** The connected Supabase interface provides read-only SQL catalogue inspection and migration execution, but no supported schema-dump artifact export, downloadable backup, or verified restore-point operation was available in this session. Catalogue inventories are not equivalent to a restorable schema dump.

Do not:
- apply production schema to Union test based only on object counts or partial catalogue output;
- reset/restore Union test without a verified recovery artifact;
- create production roles, extensions, Auth users, Storage objects, secrets, or transactional data in test;
- apply KREATIVE POD migrations to production;
- merge PR #10 or activate checkout, Paystack, or payouts.

## Safe next gate

A supported logical export/recovery mechanism must produce and independently verify:
1. a pre-import Union test recovery artifact;
2. a schema-only production application export including definitions, constraints, indexes, triggers, policies, functions, grants/default privileges, ownership and dependency metadata;
3. SHA-256 manifests;
4. a successful isolated restore/reconciliation against the exact target PostgreSQL and extension baseline.

Until those artifacts and restore results exist, the production-baseline rehearsal and migration/rollback/reapplication gate remain **BLOCKED / NO-GO**.
