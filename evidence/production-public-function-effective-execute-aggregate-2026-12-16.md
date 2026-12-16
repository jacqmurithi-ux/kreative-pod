# Production public-function effective EXECUTE coverage — aggregate and bounded capture status — 2026-12-16

PostgreSQL 17.11, read-only. Catalogue count and effective privilege aggregate were independently queried for all public functions.

## Aggregate query
```sql
select
 count(*)::bigint as public_function_count,
 count(*) filter(where has_function_privilege('anon',p.oid,'EXECUTE'))::bigint as anon_execute_count,
 count(*) filter(where has_function_privilege('authenticated',p.oid,'EXECUTE'))::bigint as authenticated_execute_count,
 count(*) filter(where has_function_privilege('service_role',p.oid,'EXECUTE'))::bigint as service_role_execute_count,
 count(*) filter(where has_function_privilege('postgres',p.oid,'EXECUTE'))::bigint as postgres_execute_count
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f';
```

Result:
- Public functions: 108
- anon EXECUTE true: 6
- authenticated EXECUTE true: 99
- service_role EXECUTE true: 108
- postgres EXECUTE true: 108

## Row-level query
The complete row-level query selected each public routine's OID, name, identity arguments, raw `proacl`, and effective EXECUTE for anon/authenticated/service_role/postgres, ordered by name/OID. The connector output was truncated. It is not persisted as a complete 108-row matrix here. The aggregate above is complete; row-level matrix must be re-exported in bounded pages of eight and saved before claiming per-function public coverage.

## Limits
The aggregate does not identify which specific six routines are anon-executable, nor which nine are not authenticated-executable. Use bounded pages to capture exact row-level identities and ACLs. Reconcile with default ACLs, memberships and session role semantics.

No production writes, grants/revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
