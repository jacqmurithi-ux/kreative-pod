# Production PostgreSQL default ACL inventory — 2026-12-17

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL: 17.11
- Source: read-only query of `pg_default_acl` joined to `pg_namespace`, ordered by owner role, schema, object class.
- Total rows returned: 27.
- Captured raw `defaclacl` and item count per owner/schema/object class. No production writes or privilege changes.

## Raw default ACL rows

Object classes: `S` = sequences; `f` = functions; `r` = tables/relations.

| Owner role | Schema | Class | ACL item count | Exact raw default ACL |
|---|---|---:|---:|---|
| postgres | public | S | 4 | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| postgres | public | f | 4 | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| postgres | public | r | 4 | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| postgres | storage | S | 4 | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| postgres | storage | f | 4 | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| postgres | storage | r | 4 | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| supabase_admin | cron | S | 1 | `{postgres=r*w*U*/supabase_admin}` |
| supabase_admin | cron | f | 1 | `{postgres=X*/supabase_admin}` |
| supabase_admin | cron | r | 1 | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| supabase_admin | extensions | S | 1 | `{postgres=r*w*U*/supabase_admin}` |
| supabase_admin | extensions | f | 1 | `{postgres=X*/supabase_admin}` |
| supabase_admin | extensions | r | 1 | `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}` |
| supabase_admin | graphql | S | 4 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | graphql | f | 4 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | graphql | r | 4 | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| supabase_admin | graphql_public | S | 4 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | graphql_public | f | 4 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | graphql_public | r | 4 | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| supabase_admin | public | S | 4 | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| supabase_admin | public | f | 4 | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| supabase_admin | public | r | 4 | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |
| supabase_admin | realtime | S | 2 | `{postgres=rwU/supabase_admin,dashboard_user=rwU/supabase_admin}` |
| supabase_admin | realtime | f | 2 | `{postgres=X/supabase_admin,dashboard_user=X/supabase_admin}` |
| supabase_admin | realtime | r | 2 | `{postgres=a*r*wdDxtm/supabase_admin,dashboard_user=arwdDxtm/supabase_admin}` |
| supabase_auth_admin | auth | S | 2 | `{postgres=rwU/supabase_auth_admin,dashboard_user=rwU/supabase_auth_admin}` |
| supabase_auth_admin | auth | f | 2 | `{postgres=X/supabase_auth_admin,dashboard_user=X/supabase_auth_admin}` |
| supabase_auth_admin | auth | r | 2 | `{postgres=arwdDxtm/supabase_auth_admin,dashboard_user=arwdDxtm/supabase_auth_admin}` |

## Reconciliation cautions

1. These are current default ACL entries by owner role/schema/object class. They do not identify the historical creator of an existing object.
2. Default ACLs apply when objects are created; they do not retroactively describe current object ACLs.
3. The 27 rows cover only entries present in `pg_default_acl`; absence of a row means built-in defaults apply unless other ownership/privilege evidence says otherwise.
4. Grant options (`*`) are preserved in the raw ACL. Do not flatten them away. The expanded ACL query showed grantable privileges in the `supabase_admin` cron/extensions defaults and in selected realtime table defaults.
5. This evidence does not yet reconcile effective role membership, all current object ACLs, schema CREATE/USAGE, or the protected schema-only dump.

## Next step

Reconcile default function ACLs specifically against the 166 current routine owners and each routine's raw `proacl`, while keeping `postgres`, `supabase_admin`, and `supabase_auth_admin` as distinct owner principals. Do not infer an object creator from its current owner.
