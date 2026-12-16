# Extension-owned function definitions — pg_stat_statements — batch 46

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL 17.11; extension pg_stat_statements 1.11.
- Three extension-owned function objects captured. Definitions are the exact `pg_get_functiondef` text returned by PostgreSQL, normalized only for Markdown line display.
- All are volatile, invoker-security (`prosecdef=false`), `proconfig=NULL`, owned by postgres.

## Capture query

```sql
SELECT e.extname,e.extversion,d.objid AS object_oid,
       n.nspname AS function_schema,p.proname,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_function_result(p.oid) AS result_type,
       p.provolatile,p.prosecdef,p.proconfig,
       pg_get_userbyid(p.proowner) AS owner_role,
       has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,
       has_function_privilege('service_role',p.oid,'EXECUTE') AS service_role_execute,
       pg_get_functiondef(p.oid) AS function_definition
FROM pg_depend d
JOIN pg_extension e ON d.refclassid='pg_extension'::regclass AND d.refobjid=e.oid
JOIN pg_proc p ON d.classid='pg_proc'::regclass AND d.objid=p.oid
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE d.deptype='e' AND e.extname='pg_stat_statements'
ORDER BY n.nspname,p.proname,identity_arguments;
```

## Exact records

| OID | Function | Result | anon/authenticated/service_role EXECUTE | Definition |
|---:|---|---|---|---|
| 16419 | extensions.pg_stat_statements(showtext boolean, OUT userid oid, OUT dbid oid, OUT toplevel boolean, OUT queryid bigint, OUT query text, OUT plans bigint, OUT total_plan_time double precision, OUT min_plan_time double precision, OUT max_plan_time double precision, OUT mean_plan_time double precision, OUT stddev_plan_time double precision, OUT calls bigint, OUT total_exec_time double precision, OUT min_exec_time double precision, OUT max_exec_time double precision, OUT mean_exec_time double precision, OUT stddev_exec_time double precision, OUT rows bigint, OUT shared_blks_hit bigint, OUT shared_blks_read bigint, OUT shared_blks_dirtied bigint, OUT shared_blks_written bigint, OUT local_blks_hit bigint, OUT local_blks_read bigint, OUT local_blks_dirtied bigint, OUT local_blks_written bigint, OUT temp_blks_read bigint, OUT temp_blks_written bigint, OUT shared_blk_read_time double precision, OUT shared_blk_write_time double precision, OUT local_blk_read_time double precision, OUT local_blk_write_time double precision, OUT temp_blk_read_time double precision, OUT temp_blk_write_time double precision, OUT wal_records bigint, OUT wal_fpi bigint, OUT wal_bytes numeric, OUT jit_functions bigint, OUT jit_generation_time double precision, OUT jit_inlining_count bigint, OUT jit_inlining_time double precision, OUT jit_optimization_count bigint, OUT jit_optimization_time double precision, OUT jit_emission_count bigint, OUT jit_emission_time double precision, OUT jit_deform_count bigint, OUT jit_deform_time double precision, OUT stats_since timestamp with time zone, OUT minmax_stats_since timestamp with time zone) | SETOF record | true / true / true | `CREATE OR REPLACE FUNCTION extensions.pg_stat_statements(showtext boolean, OUT userid oid, OUT dbid oid, OUT toplevel boolean, OUT queryid bigint, OUT query text, OUT plans bigint, OUT total_plan_time double precision, OUT min_plan_time double precision, OUT max_plan_time double precision, OUT mean_plan_time double precision, OUT stddev_plan_time double precision, OUT calls bigint, OUT total_exec_time double precision, OUT min_exec_time double precision, OUT max_exec_time double precision, OUT mean_exec_time double precision, OUT stddev_exec_time double precision, OUT rows bigint, OUT shared_blks_hit bigint, OUT shared_blks_read bigint, OUT shared_blks_dirtied bigint, OUT shared_blks_written bigint, OUT local_blks_hit bigint, OUT local_blks_read bigint, OUT local_blks_dirtied bigint, OUT local_blks_written bigint, OUT temp_blks_read bigint, OUT temp_blks_written bigint, OUT shared_blk_read_time double precision, OUT shared_blk_write_time double precision, OUT local_blk_read_time double precision, OUT local_blk_write_time double precision, OUT temp_blk_read_time double precision, OUT temp_blk_write_time double precision, OUT wal_records bigint, OUT wal_fpi bigint, OUT wal_bytes numeric, OUT jit_functions bigint, OUT jit_generation_time double precision, OUT jit_inlining_count bigint, OUT jit_inlining_time double precision, OUT jit_optimization_count bigint, OUT jit_optimization_time double precision, OUT jit_emission_count bigint, OUT jit_emission_time double precision, OUT jit_deform_count bigint, OUT jit_deform_time double precision, OUT stats_since timestamp with time zone, OUT minmax_stats_since timestamp with time zone) RETURNS SETOF record LANGUAGE c PARALLEL SAFE STRICT AS '$libdir/pg_stat_statements', $function$pg_stat_statements_1_11$function$` |
| 16402 | extensions.pg_stat_statements_info(OUT dealloc bigint, OUT stats_reset timestamp with time zone) | record | true / true / true | `CREATE OR REPLACE FUNCTION extensions.pg_stat_statements_info(OUT dealloc bigint, OUT stats_reset timestamp with time zone) RETURNS record LANGUAGE c PARALLEL SAFE STRICT AS '$libdir/pg_stat_statements', $function$pg_stat_statements_info$function$` |
| 16425 | extensions.pg_stat_statements_reset(userid oid, dbid oid, queryid bigint, minmax_only boolean) | timestamp with time zone | false / false / false | `CREATE OR REPLACE FUNCTION extensions.pg_stat_statements_reset(userid oid DEFAULT 0, dbid oid DEFAULT 0, queryid bigint DEFAULT 0, minmax_only boolean DEFAULT false) RETURNS timestamp with time zone LANGUAGE c PARALLEL SAFE STRICT AS '$libdir/pg_stat_statements', $function$pg_stat_statements_reset_1_11$function$` |

No production writes, candidate SQL changes, admin provisioning, merges or deployments.
