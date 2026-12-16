# KREATIVE POD production evidence — extension inventory batch 12

Captured: 2026-12-16 (session local date)
Project: Timau Union FC Supabase project `owvvimydkjsjlrmnzvdi`
Database server: PostgreSQL 17.11
Capture mode: read-only catalogue queries via Supabase database connector
Status: partial evidence; not a schema-only export and not a complete dependency manifest.

## Server and inventory probes

Read-only query:
```sql
select current_setting('server_version') as server_version,
       current_database() as database_name,
       (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
        where n.nspname not in ('pg_catalog','information_schema')) as non_system_function_count,
       (select count(*) from pg_extension) as extension_count,
       (select count(*) from pg_depend d join pg_extension e on e.oid=d.refobjid
        where d.refclassid='pg_extension'::regclass and d.deptype='e')
         as extension_owned_dependency_count;
```

Observed: server_version=17.11; database=postgres; non-system function count=294; installed extension count=7; extension-owned dependency rows=114.

## Installed extensions

The extension-list connector returned 80 available extension catalogue entries, but only 7 have non-null installed_version. Do not treat available-but-not-installed entries as installed.

| Extension | Version | Schema | Owner | Owned relations | Owned functions | Owned types | Total members |
|---|---:|---|---|---:|---:|---:|---:|
| pg_cron | 1.6.4 | pg_catalog | supabase_admin | 4 | 7 | 4 | 16 |
| pg_net | 0.20.4 | extensions | supabase_admin | 3 | 12 | 12 | 28 |
| pg_stat_statements | 1.11 | extensions | postgres | 2 | 3 | 4 | 9 |
| pgcrypto | 1.3 | extensions | postgres | 0 | 36 | 0 | 36 |
| plpgsql | 1.0 | pg_catalog | supabase_admin | 0 | 3 | 0 | 4 |
| supabase_vault | 0.3.1 | vault | supabase_admin | 2 | 5 | 4 | 11 |
| uuid-ossp | 1.1 | extensions | postgres | 0 | 10 | 0 | 10 |

Member counts are from a bounded aggregation over pg_depend where deptype='e'; categories shown are relations (pg_class), functions (pg_proc), types (pg_type), and total dependency members. Category counts need not sum to total because other object classes exist.

## Function inventory by schema

Read-only query:
```sql
select n.nspname as schema_name, count(*) as function_count
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname not in ('pg_catalog','information_schema')
group by n.nspname order by n.nspname;
```

| Schema | Functions |
|---|---:|
| auth | 4 |
| cron | 7 |
| extensions | 55 |
| graphql_public | 1 |
| net | 12 |
| pgbouncer | 1 |
| private | 58 |
| public | 108 |
| realtime | 19 |
| storage | 24 |
| vault | 5 |
| **Total** | **294** |

## Limitations and next capture

- This batch establishes the installed extension set and aggregate extension-member counts only. It does not enumerate every member identity or dependency edge.
- Function counts are not function definitions. Exact source, identity arguments, owner, ACL, security mode, volatility, configuration and dependencies remain to be captured in bounded batches.
- No relation/trigger/constraint/type dependency manifest is claimed complete.
- Supabase connector extension listing includes many available extensions with null installed_version; those are not evidence of installation.
- This is not the requested PostgreSQL schema-only dump. An authorized client-side `pg_dump --schema-only` remains required.
- No production writes, migrations, role changes, policy changes, or candidate SQL execution occurred.
- No SHA-256 is claimed for this evidence file; the digest must be generated from the actual exported file and independently checked in a client-side environment.

## Release gate

NO-GO. PR #1 remains a draft. Do not merge candidate SQL, provision marketplace admins, or modify production until the complete evidence set, baseline reconstruction, reconciliation, replay tests, integration tests, and independently verified checksums exist.
