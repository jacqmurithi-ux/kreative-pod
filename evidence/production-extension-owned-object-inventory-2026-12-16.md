# Production PostgreSQL extension inventory and owned-object counts — 2026-12-16

Project: KREATIVE POD production Supabase project `owvvimydkjsjlrmnzvdi`
Server version in workstream: PostgreSQL 17.11
Capture: read-only catalogue queries. No writes.

## Installed extensions

Query:
```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 pg_get_userbyid(e.extowner) as extension_owner
from pg_extension e left join pg_namespace n on n.oid=e.extnamespace
order by e.extname;
```

| Extension | Version | Schema | Owner |
|---|---|---|---|
| pg_cron | 1.6.4 | pg_catalog (catalog query namespace field) | supabase_admin |
| pg_net | 0.20.4 | extensions | supabase_admin |
| pg_stat_statements | 1.11 | extensions | postgres |
| pgcrypto | 1.3 | extensions | postgres |
| plpgsql | 1.0 | pg_catalog | supabase_admin |
| supabase_vault | 0.3.1 | vault | supabase_admin |
| uuid-ossp | 1.1 | extensions | postgres |

## Extension-owned object counts

Query:
```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 d.classid::regclass::text as catalog_class,count(*)::bigint as owned_object_count
from pg_depend d join pg_extension e on e.oid=d.refobjid
left join pg_namespace n on n.oid=e.extnamespace
where d.refclassid='pg_extension'::regclass and d.deptype='e'
group by e.extname,e.extversion,n.nspname,d.classid
order by e.extname,catalog_class;
```

| Extension | Catalog class | Count |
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

## Extension-owned function sample

A bounded query of extension-dependent `pg_proc` objects returned:
- pg_cron: 7 functions
- pg_net: 12 functions
- pg_stat_statements: 3 functions
- pgcrypto: 36 functions
- plpgsql: 3 functions
- supabase_vault: 5 functions
- uuid-ossp: 10 functions

The function query was limited to 80 rows and returned 80? It returned 80-or-fewer entries in the connector response; do not use that as a complete object manifest. The aggregate class counts above are the reliable bounded counts. Full names/signatures and all extension-owned object classes still require paginated export.

## Dependency limitations
These counts describe objects directly marked extension-owned by `pg_depend.deptype='e'`. They are not the broader dependency closure from marketplace objects to extension objects or vice versa. Do not treat this as the required marketplace dependency manifest.

## Outstanding
- Paginated complete extension-owned object list, including all object classes and exact identifiers.
- Bounded dependency closure for marketplace tables, routines, triggers, constraints, types, and referenced extension objects.
- Complete private function source inventory.
- Authorized client-side PostgreSQL 17.11 schema-only dump, baseline reconstruction, candidate SQL reconciliation, forward-only delta, replay/integration tests and independently verified SHA-256.

Read-only capture only. No production writes, grants/revokes, migrations, or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
