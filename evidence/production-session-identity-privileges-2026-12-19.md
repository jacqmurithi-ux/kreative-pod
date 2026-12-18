# Production session identity and privilege evidence — 2026-12-19

**Status: BLOCKING / NOT A VERIFIED READ-ONLY EXTRACTION IDENTITY**

Project: `owvvimydkjsjlrmnzvdi` (Timau Union FC)
Server: PostgreSQL 17.11 (`server_version_num=170011`)
Capture date: 2026-12-19 (Africa/Nairobi)
Capture path: existing Supabase MCP `execute_sql` connector session.
Scope: read-only catalog inspection only. No production DDL, DML, grants, role changes, migrations, export, or replay were performed.

## Executive finding

The connector session is authenticated as `postgres` for both `current_user` and `session_user`. The connector's SQL interface accepts a project ID, SQL text, and account link; it does not expose a database username/password or independent-session selector. An earlier `SET ROLE supabase_read_only_user` attempt failed with SQLSTATE `42501` (permission denied to set role).

The catalog role `supabase_read_only_user` is LOGIN-enabled and has `default_transaction_read_only=on`, but it also has `BYPASSRLS=true`, inherits `pg_read_all_data` and `pg_monitor`, and has effective write-capable privileges on several relations and a sequence. It is **not certified** as a least-privilege read-only production extraction identity. The inspection below evaluates its effective privileges from the privileged connector session; it does not authenticate as that role.

No attempt was made to grant additional privileges, change role attributes, alter memberships, or bypass the failed identity check.

## Query 1 — session, role attributes, memberships and privilege summary

Exact SQL submitted:

```sql
SELECT 'session' AS section, jsonb_build_object(
  'current_user', current_user,
  'session_user', session_user,
  'current_database', current_database(),
  'server_version', current_setting('server_version'),
  'server_version_num', current_setting('server_version_num')
) AS result
UNION ALL
SELECT 'target_role', to_jsonb(r)
FROM (
  SELECT oid, rolname, rolsuper, rolinherit, rolcreaterole, rolcreatedb,
         rolcanlogin, rolreplication, rolbypassrls, rolconnlimit,
         rolvaliduntil, rolconfig
  FROM pg_roles
  WHERE rolname = 'supabase_read_only_user'
) r
UNION ALL
SELECT 'memberships', COALESCE(jsonb_agg(jsonb_build_object(
  'granted_role', parent.rolname,
  'member', member.rolname,
  'grantor', grantor.rolname,
  'admin_option', m.admin_option,
  'inherit_option', m.inherit_option,
  'set_option', m.set_option
) ORDER BY parent.rolname), '[]'::jsonb)
FROM pg_auth_members m
JOIN pg_roles parent ON parent.oid = m.roleid
JOIN pg_roles member ON member.oid = m.member
JOIN pg_roles grantor ON grantor.oid = m.grantor
WHERE member.rolname = 'supabase_read_only_user'
UNION ALL
SELECT 'schemas', COALESCE(jsonb_agg(jsonb_build_object(
  'schema', n.nspname,
  'usage', has_schema_privilege('supabase_read_only_user', n.oid, 'USAGE'),
  'create', has_schema_privilege('supabase_read_only_user', n.oid, 'CREATE')
) ORDER BY n.nspname), '[]'::jsonb)
FROM pg_namespace n
WHERE n.nspname NOT LIKE 'pg_temp_%' AND n.nspname NOT LIKE 'pg_toast_temp_%'
UNION ALL
SELECT 'database_privileges', jsonb_build_object(
  'connect', has_database_privilege('supabase_read_only_user', current_database(), 'CONNECT'),
  'create', has_database_privilege('supabase_read_only_user', current_database(), 'CREATE'),
  'temporary', has_database_privilege('supabase_read_only_user', current_database(), 'TEMP')
)
UNION ALL
SELECT 'relation_privilege_summary', jsonb_build_object(
  'relations_visible_to_catalog_query', count(*),
  'select', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'SELECT')),
  'insert', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'INSERT')),
  'update', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'UPDATE')),
  'delete', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'DELETE')),
  'truncate', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'TRUNCATE')),
  'references', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'REFERENCES')),
  'trigger', count(*) FILTER (WHERE has_table_privilege('supabase_read_only_user', c.oid, 'TRIGGER'))
)
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT LIKE 'pg_temp_%' AND n.nspname NOT LIKE 'pg_toast_temp_%'
  AND c.relkind IN ('r','p','v','m','f')
UNION ALL
SELECT 'sequence_privilege_summary', jsonb_build_object(
  'sequences', count(*),
  'usage', count(*) FILTER (WHERE has_sequence_privilege('supabase_read_only_user', c.oid, 'USAGE')),
  'select', count(*) FILTER (WHERE has_sequence_privilege('supabase_read_only_user', c.oid, 'SELECT')),
  'update', count(*) FILTER (WHERE has_sequence_privilege('supabase_read_only_user', c.oid, 'UPDATE'))
)
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'S'
  AND n.nspname NOT LIKE 'pg_temp_%' AND n.nspname NOT LIKE 'pg_toast_temp_%'
UNION ALL
SELECT 'function_privilege_summary', jsonb_build_object(
  'routines', count(*),
  'execute', count(*) FILTER (WHERE has_function_privilege('supabase_read_only_user', p.oid, 'EXECUTE'))
)
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname NOT LIKE 'pg_temp_%' AND n.nspname NOT LIKE 'pg_toast_temp_%';
```

Returned rows (preserved from connector response):

```json
[
  {"section":"session","result":{"current_user":"postgres","session_user":"postgres","server_version":"17.11","current_database":"postgres","server_version_num":"170011"}},
  {"section":"target_role","result":{"oid":"16430","rolname":"supabase_read_only_user","rolsuper":false,"rolconfig":["default_transaction_read_only=on"],"rolinherit":true,"rolcanlogin":true,"rolcreatedb":false,"rolbypassrls":true,"rolconnlimit":-1,"rolcreaterole":false,"rolvaliduntil":null,"rolreplication":false}},
  {"section":"memberships","result":[
    {"member":"supabase_read_only_user","grantor":"supabase_admin","set_option":true,"admin_option":false,"granted_role":"pg_monitor","inherit_option":true},
    {"member":"supabase_read_only_user","grantor":"supabase_admin","set_option":true,"admin_option":false,"granted_role":"pg_read_all_data","inherit_option":true}
  ]},
  {"section":"schemas","result":[
    {"usage":true,"create":false,"schema":"auth"},
    {"usage":true,"create":false,"schema":"cron"},
    {"usage":true,"create":false,"schema":"extensions"},
    {"usage":true,"create":false,"schema":"graphql"},
    {"usage":true,"create":false,"schema":"graphql_public"},
    {"usage":true,"create":false,"schema":"information_schema"},
    {"usage":true,"create":false,"schema":"net"},
    {"usage":true,"create":false,"schema":"pg_catalog"},
    {"usage":true,"create":false,"schema":"pg_toast"},
    {"usage":true,"create":false,"schema":"pgbouncer"},
    {"usage":true,"create":false,"schema":"private"},
    {"usage":true,"create":false,"schema":"public"},
    {"usage":true,"create":false,"schema":"realtime"},
    {"usage":true,"create":false,"schema":"storage"},
    {"usage":true,"create":false,"schema":"supabase_migrations"},
    {"usage":true,"create":false,"schema":"vault"}
  ]},
  {"section":"database_privileges","result":{"create":false,"connect":true,"temporary":true}},
  {"section":"relation_privilege_summary","result":{"delete":3,"insert":2,"update":3,"select":338,"trigger":2,"truncate":2,"references":2,"relations_visible_to_catalog_query":338}},
  {"section":"sequence_privilege_summary","result":{"usage":1,"select":14,"update":1,"sequences":14}},
  {"section":"function_privilege_summary","result":{"execute":3400,"routines":3624}}
]
```

## Query 2 — explicit write grants, RLS exposure and executable SECURITY DEFINER routines

Exact SQL submitted:

```sql
WITH writable_relations AS (
 SELECT n.nspname, c.relname, c.relkind,
        array_remove(ARRAY[
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'INSERT') THEN 'INSERT' END,
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'UPDATE') THEN 'UPDATE' END,
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'DELETE') THEN 'DELETE' END,
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'TRUNCATE') THEN 'TRUNCATE' END,
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'REFERENCES') THEN 'REFERENCES' END,
          CASE WHEN has_table_privilege('supabase_read_only_user',c.oid,'TRIGGER') THEN 'TRIGGER' END
        ],NULL) AS write_privileges
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE c.relkind IN ('r','p','v','m','f')
   AND n.nspname NOT LIKE 'pg_temp_%' AND n.nspname NOT LIKE 'pg_toast_temp_%'
)
SELECT 'writable_relations' AS section,
       COALESCE(jsonb_agg(to_jsonb(w) ORDER BY nspname,relname),'[]'::jsonb) AS result
FROM writable_relations w WHERE cardinality(write_privileges)>0
UNION ALL
SELECT 'writable_sequences',
       COALESCE(jsonb_agg(jsonb_build_object('schema',n.nspname,'sequence',c.relname,
         'usage',has_sequence_privilege('supabase_read_only_user',c.oid,'USAGE'),
         'update',has_sequence_privilege('supabase_read_only_user',c.oid,'UPDATE'))
         ORDER BY n.nspname,c.relname),'[]'::jsonb)
FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE c.relkind='S'
  AND (has_sequence_privilege('supabase_read_only_user',c.oid,'USAGE')
       OR has_sequence_privilege('supabase_read_only_user',c.oid,'UPDATE'))
UNION ALL
SELECT 'rls_bypass_exposure',
       jsonb_build_object(
        'bypassrls', r.rolbypassrls,
        'pg_read_all_data_member', pg_has_role('supabase_read_only_user','pg_read_all_data','MEMBER'),
        'tables_with_rls', count(*) FILTER (WHERE c.relrowsecurity),
        'rls_tables_selectable', count(*) FILTER (WHERE c.relrowsecurity AND has_table_privilege('supabase_read_only_user',c.oid,'SELECT')),
        'rls_tables_force_rls', count(*) FILTER (WHERE c.relrowsecurity AND c.relforcerowsecurity)
       )
FROM pg_roles r CROSS JOIN pg_class c
JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE r.rolname='supabase_read_only_user'
  AND c.relkind IN ('r','p') AND n.nspname NOT LIKE 'pg_temp_%'
GROUP BY r.rolbypassrls
UNION ALL
SELECT 'execute_privileged_routines',
       COALESCE(jsonb_agg(jsonb_build_object(
        'schema',n.nspname,'routine',p.proname,
        'security_definer',p.prosecdef,
        'language',l.lanname,
        'volatility',p.provolatile
       ) ORDER BY n.nspname,p.proname),'[]'::jsonb)
FROM pg_proc p
JOIN pg_namespace n ON n.oid=p.pronamespace
JOIN pg_language l ON l.oid=p.prolang
WHERE has_function_privilege('supabase_read_only_user',p.oid,'EXECUTE')
  AND p.prosecdef
  AND n.nspname NOT IN ('pg_catalog','information_schema');
```

Returned rows (preserved from connector response):

```json
[
  {"section":"writable_relations","result":[
    {"nspname":"cron","relkind":"r","relname":"job_run_details","write_privileges":["DELETE"]},
    {"nspname":"net","relkind":"r","relname":"_http_response","write_privileges":["INSERT","UPDATE","DELETE","TRUNCATE","REFERENCES","TRIGGER"]},
    {"nspname":"net","relkind":"r","relname":"http_request_queue","write_privileges":["INSERT","UPDATE","DELETE","TRUNCATE","REFERENCES","TRIGGER"]},
    {"nspname":"pg_catalog","relkind":"v","relname":"pg_settings","write_privileges":["UPDATE"]}
  ]},
  {"section":"writable_sequences","result":[
    {"usage":true,"schema":"net","update":true,"sequence":"http_request_queue_id_seq"}
  ]},
  {"section":"rls_bypass_exposure","result":{
    "bypassrls":true,
    "tables_with_rls":105,
    "rls_tables_force_rls":0,
    "rls_tables_selectable":105,
    "pg_read_all_data_member":true
  }},
  {"section":"execute_privileged_routines","result":[
    {"schema":"private","routine":"kit_guard_first_aid_update","language":"plpgsql","volatility":"v","security_definer":true},
    {"schema":"private","routine":"kit_guard_insert","language":"plpgsql","volatility":"v","security_definer":true},
    {"schema":"private","routine":"kit_guard_item_update","language":"plpgsql","volatility":"v","security_definer":true},
    {"schema":"private","routine":"kit_guard_movement","language":"plpgsql","volatility":"v","security_definer":true},
    {"schema":"private","routine":"kit_notify_attention","language":"plpgsql","volatility":"v","security_definer":true}
  ]}
]
```

## Interpretation and limitations

1. **Session identity:** The observed connector session is `postgres`, not `supabase_read_only_user`.
2. **Role attributes:** The target role is non-superuser and lacks CREATEROLE/CREATEDB/REPLICATION, but `BYPASSRLS=true`.
3. **Memberships:** It inherits `pg_read_all_data` and `pg_monitor`; both memberships have SET and INHERIT enabled, with no ADMIN OPTION. Grantor shown is `supabase_admin`.
4. **Write capability:** Effective privilege checks show write privileges on the four listed relations and UPDATE/USAGE on `net.http_request_queue_id_seq`. This is incompatible with claiming least-privilege read-only access.
5. **RLS:** 105 RLS-enabled tables are selectable; none is FORCE ROW LEVEL SECURITY. Since the role has BYPASSRLS, RLS must not be treated as a boundary for this role.
6. **Routine execution:** 3,400 of 3,624 catalog-visible routines report effective EXECUTE. Five non-system SECURITY DEFINER routines in `private` were identified. This is a list of executable routines, not proof that each routine is safe or unsafe; function bodies and side effects require separate review.
7. **Connector limitation:** The available connector action has no independent DB identity parameter. The failed SET ROLE attempt does not establish whether a separate direct login could succeed; it establishes only that this connector session cannot assume the target role.
8. **Scope limitation:** These are role-privilege checks evaluated from the privileged connector session, not a direct authenticated-role test. No full production schema snapshot or extraction was attempted.

## Required follow-up

- Do not use this role for production extraction unless a separately authenticated identity and a complete least-privilege assessment are established.
- Do not grant, revoke, alter role attributes, change memberships, or modify production objects merely to make the test pass.
- Continue exporter work and restore/reconciliation tests only against isolated PostgreSQL 17.11 fixtures with synthetic data.
- Keep production export/replay blocked; keep PR #15 Draft and unmerged.
- Reassess the identity gate only when an independently authenticated, demonstrably read-only session can be established.

## Release state at capture

- Production schema changes: none.
- Grants or migrations: none.
- Production export/replay: not authorized; not performed.
- PR #15: Draft, open, unmerged.
- Overall recovery gate: **NOT PASSED**.
