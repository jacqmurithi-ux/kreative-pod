# Production PostgreSQL extension inventory — 2026-12-16

- Project: `owvvimydkjsjlrmnzvdi`
- Method: read-only queries against `pg_extension`, `pg_namespace` and `pg_depend`.
- Scope: installed extensions and objects directly marked as extension members through dependency type `e`.
- Limitation: this records direct extension-owned catalog objects, not all transitive dependencies or all runtime dependencies of marketplace functions.

## Installed extensions

| Extension | Version | Schema | Owner |
|---|---:|---|---|
| pg_cron | 1.6.4 | pg_catalog | supabase_admin |
| pg_net | 0.20.4 | extensions | supabase_admin |
| pg_stat_statements | 1.11 | extensions | postgres |
| pgcrypto | 1.3 | extensions | postgres |
| plpgsql | 1.0 | pg_catalog | supabase_admin |
| supabase_vault | 0.3.1 | vault | supabase_admin |
| uuid-ossp | 1.1 | extensions | postgres |

## Corrected direct extension-member counts

The first exploratory query used an incorrect dependency catalog-class predicate and returned zero rows; that output is discarded. The corrected query groups the extension-member dependency rows by their actual object catalog.

| Extension | Object catalog | Count |
|---|---|---:|
| pg_cron | pg_class | 4 |
| pg_cron | pg_namespace | 1 |
| pg_cron | pg_proc | 7 |
| pg_cron | pg_type | 4 |
| pg_net | pg_class | 3 |
| pg_net | pg_namespace | 1 |
| pg_net | pg_proc | 12 |
| pg_net | pg_type | 12 |
| pg_stat_statements | pg_class | 2 |
| pg_stat_statements | pg_proc | 3 |
| pg_stat_statements | pg_type | 4 |
| pgcrypto | pg_proc | 36 |
| plpgsql | pg_language | 1 |
| plpgsql | pg_proc | 3 |
| supabase_vault | pg_class | 2 |
| supabase_vault | pg_proc | 5 |
| supabase_vault | pg_type | 4 |
| uuid-ossp | pg_proc | 10 |

## Query: installed extensions

```sql
select e.extname,e.extversion,n.nspname as extension_schema,
       pg_get_userbyid(e.extowner) as extension_owner
from pg_extension e
join pg_namespace n on n.oid=e.extnamespace
order by e.extname;
```

## Query: direct extension members

```sql
select
  e.extname,e.extversion,n.nspname as extension_schema,
  pg_get_userbyid(e.extowner) as extension_owner,
  d.classid::regclass::text as owned_object_catalog,
  count(*) as owned_object_count
from pg_extension e
join pg_depend d on d.refclassid='pg_extension'::regclass
  and d.refobjid=e.oid and d.deptype='e'
join pg_namespace n on n.oid=e.extnamespace
group by e.extname,e.extversion,n.nspname,e.extowner,d.classid
order by e.extname,d.classid::regclass::text;
```

## Reconciliation notes

- Extension ownership is mixed: `postgres` and `supabase_admin`.
- Do not attempt to recreate, update, or drop these extensions as part of the marketplace delta without a separately reviewed need and explicit authorization.
- The dependency manifest must distinguish extension membership (`deptype='e'`) from ordinary object dependencies and extension transitive dependencies.
- Exact extension configuration, shared preload settings, extension configuration tables and external runtime dependencies are not fully represented by this inventory.
- No production writes or extension changes were executed.
