# Production PostgreSQL role attributes — 2026-12-17

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL: 17.11
- Source: read-only `pg_roles` query for the named operational, API and built-in roles.
- Rows returned: 20.
- Captured: SUPERUSER, INHERIT, CREATEROLE, CREATEDB, LOGIN, REPLICATION, BYPASSRLS, connection limit and validity timestamp.
- No role attributes or memberships were modified.

| Role | Superuser | Inherit | Create role | Create DB | Login | Replication | Bypass RLS |
|---|---:|---:|---:|---:|---:|---:|---:|
| anon | false | true | false | false | false | false | false |
| authenticated | false | true | false | false | false | false | false |
| authenticator | false | false | false | false | true | false | false |
| dashboard_user | false | true | true | true | false | true | false |
| pg_create_subscription | false | true | false | false | false | false | false |
| pg_monitor | false | true | false | false | false | false | false |
| pg_read_all_data | false | true | false | false | false | false | false |
| pg_read_all_settings | false | true | false | false | false | false | false |
| pg_read_all_stats | false | true | false | false | false | false | false |
| pg_signal_backend | false | true | false | false | false | false | false |
| pg_stat_scan_tables | false | true | false | false | false | false | false |
| postgres | false | true | true | true | true | true | true |
| service_role | false | true | false | false | false | false | true |
| supabase_admin | true | true | true | true | true | true | true |
| supabase_auth_admin | false | false | true | false | true | false | false |
| supabase_etl_admin | false | true | false | false | true | true | true |
| supabase_privileged_role | false | true | false | false | false | false | false |
| supabase_read_only_user | false | true | false | false | true | false | true |
| supabase_realtime_admin | false | false | false | false | false | false | false |
| supabase_storage_admin | false | false | true | false | true | false | false |

All returned roles have `rolconnlimit=-1` and `rolvaliduntil=NULL`.

## Security interpretation

- `supabase_admin` is the only listed SUPERUSER.
- `postgres` is not marked SUPERUSER in this catalog snapshot, but has CREATEROLE, CREATEDB, LOGIN, REPLICATION and BYPASSRLS, plus admin-option memberships captured in the direct membership inventory.
- `service_role` has BYPASSRLS despite not being SUPERUSER; that attribute is material to effective RLS/security review.
- `supabase_etl_admin` and `supabase_read_only_user` are LOGIN roles with BYPASSRLS; their memberships and actual use must be reviewed in the protected export and operational context.
- `dashboard_user` has CREATEROLE, CREATEDB and REPLICATION even though LOGIN is false in this snapshot; do not infer it is an ordinary application role.
- `anon` and `authenticated` are NOLOGIN roles; `authenticator` is LOGIN and has non-inheriting SET ROLE memberships to the API roles.
- These are role attributes only, not a full authorization proof. Membership closure, object grants, schema privileges, connection paths and protected dump reconciliation remain necessary.

## Limits

This is a bounded role list, not a census of every database role. The separate role inventory and role-membership artifacts should be joined by role OID in the protected schema/cluster baseline. No production writes or privilege changes.
