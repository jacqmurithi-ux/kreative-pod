# Extension-owned function definitions — pg_cron — batch 44

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL 17.11; extension pg_cron 1.6.4.
- Source: direct `pg_depend` extension ownership edges (`deptype='e'`) joined to `pg_proc`.
- Seven function objects captured. Definitions, identity arguments, result, volatility, SECURITY DEFINER flag, function configuration, owner and effective EXECUTE checks for anon/authenticated/service_role are retained.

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
WHERE d.deptype='e' AND e.extname='pg_cron'
ORDER BY n.nspname,p.proname,identity_arguments;
```

## Exact function records

| OID | Function identity | Result | Owner | anon/authenticated/service_role EXECUTE | Definition |
|---:|---|---|---|---|---|
| 18557 | cron.alter_job(job_id bigint, schedule text, command text, database text, username text, active boolean) | void | supabase_admin | false / false / false | `CREATE OR REPLACE FUNCTION cron.alter_job(job_id bigint, schedule text DEFAULT NULL::text, command text DEFAULT NULL::text, database text DEFAULT NULL::text, username text DEFAULT NULL::text, active boolean DEFAULT NULL::boolean) RETURNS void LANGUAGE c AS '$libdir/pg_cron', $function$cron_alter_job$function$` |
| 18539 | cron.job_cache_invalidate() | trigger | supabase_admin | true / true / true | `CREATE OR REPLACE FUNCTION cron.job_cache_invalidate() RETURNS trigger LANGUAGE c AS '$libdir/pg_cron', $function$cron_job_cache_invalidate$function$` |
| 18556 | cron.schedule(job_name text, schedule text, command text) | bigint | supabase_admin | true / true / true | `CREATE OR REPLACE FUNCTION cron.schedule(job_name text, schedule text, command text) RETURNS bigint LANGUAGE c AS '$libdir/pg_cron', $function$cron_schedule_named$function$` |
| 18537 | cron.schedule(schedule text, command text) | bigint | supabase_admin | true / true / true | `CREATE OR REPLACE FUNCTION cron.schedule(schedule text, command text) RETURNS bigint LANGUAGE c STRICT AS '$libdir/pg_cron', $function$cron_schedule$function$` |
| 18558 | cron.schedule_in_database(job_name text, schedule text, command text, database text, username text, active boolean) | bigint | supabase_admin | false / false / false | `CREATE OR REPLACE FUNCTION cron.schedule_in_database(job_name text, schedule text, command text, database text, username text DEFAULT NULL::text, active boolean DEFAULT true) RETURNS bigint LANGUAGE c AS '$libdir/pg_cron', $function$cron_schedule_named$function$` |
| 18538 | cron.unschedule(job_id bigint) | boolean | supabase_admin | true / true / true | `CREATE OR REPLACE FUNCTION cron.unschedule(job_id bigint) RETURNS boolean LANGUAGE c STRICT AS '$libdir/pg_cron', $function$cron_unschedule$function$` |
| 18568 | cron.unschedule(job_name text) | boolean | supabase_admin | true / true / true | `CREATE OR REPLACE FUNCTION cron.unschedule(job_name text) RETURNS boolean LANGUAGE c STRICT AS '$libdir/pg_cron', $function$cron_unschedule_named$function$` |

For all seven rows, `provolatile=v`, `prosecdef=false`, `proconfig=NULL`. The definitions are C-language extension entry points; these are the exact `pg_get_functiondef` outputs captured, not reimplemented bodies.

No production writes, candidate SQL changes, admin provisioning, merges or deployments.
