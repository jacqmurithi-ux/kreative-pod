# Production default ACL raw capture — batch 34

- Project ref: `owvvimydkjsjlrmnzvdi` (Timau Union FC)
- Server version: PostgreSQL 17.11
- Connected role: `postgres`
- Capture method: read-only `SELECT` from `pg_default_acl`
- Scope: all rows returned by the catalogue query (27 rows); no LIMIT truncation was applied to this query.
- Query:

```sql
SELECT current_setting('server_version') AS server_version,
       current_user AS connected_role,
       d.oid AS default_acl_oid,
       pg_get_userbyid(d.defaclrole) AS owner_role,
       COALESCE(n.nspname, '<all schemas>') AS schema_name,
       d.defaclobjtype AS object_class,
       d.defaclacl::text AS raw_default_acl
FROM pg_default_acl AS d
LEFT JOIN pg_namespace AS n ON n.oid = d.defaclnamespace
ORDER BY owner_role, schema_name, object_class;
```

## Raw rows

| OID | Owner role | Schema | Class | Raw default ACL |
|---:|---|---|:---:|---|
| 16490 | postgres | public | S | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| 16489 | postgres | public | f | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| 16488 | postgres | public | r | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| 16546 | postgres | storage | S | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| 16545 | postgres | storage | f | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| 16544 | postgres | storage | r | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| 18571 | supabase_admin | cron | S | `{postgres=r*w*U*/supabase_admin}` |
| 18570 | supabase_admin | cron | f | `{postgres=X*/supabase_admin}` |
| 18569 | supabase_admin | cron | r | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| 16632 | supabase_admin | extensions | S | `{postgres=r*w*U*/supabase_admin}` |
| 16631 | supabase_admin | extensions | f | `{postgres=X*/supabase_admin}` |
| 16630 | supabase_admin | extensions | r | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| 16587 | supabase_admin | graphql | S | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| 16586 | supabase_admin | graphql | f | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| 16585 | supabase_admin | graphql | r | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| 16567 | supabase_admin | graphql_public | S | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| 16566 | supabase_admin | graphql_public | f | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| 16565 | supabase_admin | graphql_public | r | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| 16491 | supabase_admin | public | S | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| 16493 | supabase_admin | public | f | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| 16492 | supabase_admin | public | r | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| 16557 | supabase_admin | realtime | S | `{postgres=rwU/supabase_admin,dashboard_user=rwU/supabase_admin}` |
| 16558 | supabase_admin | realtime | f | `{postgres=X/supabase_admin,dashboard_user=X/supabase_admin}` |
| 16556 | supabase_admin | realtime | r | `{postgres=a*r*wdDxtm/supabase_admin,dashboard_user=arwdDxtm/supabase_admin}` |
| 16553 | supabase_auth_admin | auth | S | `{postgres=rwU/supabase_auth_admin,dashboard_user=rwU/supabase_auth_admin}` |
| 16554 | supabase_auth_admin | auth | f | `{postgres=X/supabase_auth_admin,dashboard_user=X/supabase_auth_admin}` |
| 16552 | supabase_auth_admin | auth | r | `{postgres=arwdDxtm/supabase_auth_admin,dashboard_user=arwdDxtm/supabase_auth_admin}` |

## Completeness cross-check

A separate aggregate query returned:
- `total_default_acl_rows = 27`
- `owner_role_count = 3`
- `object_class_count = 3`
- owner roles: `postgres, supabase_admin, supabase_auth_admin`
- object class codes: `f, r, S`
- expanded ACL grantee entries via `aclexplode`: `312`

The capture establishes the current catalogue rows, not that every application/creator role capable of creating objects has been enumerated outside `pg_default_acl`. Role membership and schema CREATE privilege paths must still be reconciled separately.

## Aggregate verification query

```sql
SELECT
  (SELECT count(*) FROM pg_default_acl) AS total_default_acl_rows,
  (SELECT count(DISTINCT defaclrole) FROM pg_default_acl) AS owner_role_count,
  (SELECT count(DISTINCT defaclobjtype) FROM pg_default_acl) AS object_class_count,
  (SELECT string_agg(DISTINCT pg_get_userbyid(defaclrole), ', ' ORDER BY pg_get_userbyid(defaclrole)) FROM pg_default_acl) AS owner_roles,
  (SELECT string_agg(DISTINCT defaclobjtype::text, ', ' ORDER BY defaclobjtype::text) FROM pg_default_acl) AS object_class_codes,
  (SELECT count(*) FROM pg_default_acl d CROSS JOIN LATERAL aclexplode(d.defaclacl) a) AS expanded_acl_grantee_entries;
```

No production writes were performed. This artifact is a raw catalogue evidence batch, not a completed schema export or release approval.
