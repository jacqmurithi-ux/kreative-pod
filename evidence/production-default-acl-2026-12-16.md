# PostgreSQL default ACL evidence — 2026-12-16

Project: KREATIVE POD production Supabase project `owvvimydkjsjlrmnzvdi`
Server version reported in this workstream: PostgreSQL 17.11
Capture type: read-only catalogue query. No changes made.

## Query
```sql
select d.oid, pg_get_userbyid(d.defaclrole) as creator_role,
 coalesce(n.nspname,'(global)') as schema_name,
 d.defaclobjtype as object_class,
 d.defaclacl::text as raw_default_acl
from pg_default_acl d
left join pg_namespace n on n.oid=d.defaclnamespace
order by creator_role,schema_name,object_class;
```

## Results
26 rows returned. Raw ACLs below are preserved exactly as returned.

| Creator role | Schema | Class | OID | Raw default ACL |
|---|---|---:|---:|---|
| postgres | public | S | 16490 | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| postgres | public | f | 16489 | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| postgres | public | r | 16488 | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| postgres | storage | S | 16546 | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| postgres | storage | f | 16545 | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| postgres | storage | r | 16544 | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| supabase_admin | cron | S | 18571 | `{postgres=r*w*U*/supabase_admin}` |
| supabase_admin | cron | f | 18570 | `{postgres=X*/supabase_admin}` |
| supabase_admin | cron | r | 18569 | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| supabase_admin | extensions | S | 16632 | `{postgres=r*w*U*/supabase_admin}` |
| supabase_admin | extensions | f | 16631 | `{postgres=X*/supabase_admin}` |
| supabase_admin | extensions | r | 16630 | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| supabase_admin | graphql | S | 16587 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | graphql | f | 16586 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | graphql | r | 16585 | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| supabase_admin | graphql_public | S | 16567 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | graphql_public | f | 16566 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | graphql_public | r | 16565 | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| supabase_admin | public | S | 16491 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | public | f | 16493 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | public | r | 16492 | `{postgres=arwdDxtm,anon=arwdDxtm,authenticated=arwdDxtm,service_role=arwdDxtm}` |
| supabase_admin | realtime | S | 16557 | `{postgres=rwU/supabase_admin,dashboard_user=rwU/supabase_admin}` |
| supabase_admin | realtime | f | 16558 | `{postgres=X/supabase_admin,dashboard_user=X/supabase_admin}` |
| supabase_admin | realtime | r | 16556 | `{postgres=a*r*wdDxtm/supabase_admin,dashboard_user=arwdDxtm/supabase_admin}` |
| supabase_auth_admin | auth | S | 16553 | `{postgres=rwU/supabase_auth_admin,dashboard_user=rwU/supabase_auth_admin}` |
| supabase_auth_admin | auth | f | 16554 | `{postgres=X/supabase_auth_admin,dashboard_user=X/supabase_auth_admin}` |
| supabase_auth_admin | auth | r | 16552 | `{postgres=arwdDxtm/supabase_auth_admin,dashboard_user=arwdDxtm/supabase_auth_admin}` |

## Interpretation boundaries
- PostgreSQL object class codes: `r` = tables/views, `S` = sequences, `f` = functions/routines.
- This is the exact set of rows visible in `pg_default_acl` at capture time, not a statement that all possible creator roles have entries. Roles without rows use PostgreSQL built-in defaults.
- These ACLs must be kept separate from per-object `proacl`, schema ACLs, inherited role memberships, and effective privilege checks.
- The `postgres` and `supabase_admin` creator-role entries for public overlap but are distinct defaults and must not be collapsed.
- This capture is not yet limited to marketplace-owned objects; it is a full pg_default_acl inventory.

## Outstanding
Role membership graph and `has_function_privilege` checks remain separate captures. Complete function pagination, bounded dependencies, authorized client-side PostgreSQL 17.11 schema-only dump, baseline reconstruction, candidate SQL reconciliation, replay/integration tests and independent SHA-256 verification remain incomplete.

Read-only capture only. No production writes, grants, revokes, candidate migrations, or schema changes.

Release NO-GO. PR #1 remains a draft.
