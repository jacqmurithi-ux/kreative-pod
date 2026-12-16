# Production PostgreSQL role membership edges — 2026-12-17

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL: 17.11
- Source: read-only `pg_auth_members` joined to `pg_roles` for member and granted-role names.
- Rows returned: 24 direct membership edges.
- Fields retained: member, granted role, `admin_option`, `inherit_option`, `set_option`.
- No role membership or privilege changes were made.

| Member role | Granted role | Admin option | Inherit option | Set option |
|---|---|---:|---:|---:|
| authenticator | anon | false | false | true |
| authenticator | authenticated | false | false | true |
| authenticator | service_role | false | false | true |
| pg_monitor | pg_read_all_settings | false | true | true |
| pg_monitor | pg_read_all_stats | false | true | true |
| pg_monitor | pg_stat_scan_tables | false | true | true |
| postgres | anon | true | true | true |
| postgres | authenticated | true | true | true |
| postgres | authenticator | true | true | true |
| postgres | pg_create_subscription | true | true | true |
| postgres | pg_monitor | true | true | true |
| postgres | pg_read_all_data | true | true | true |
| postgres | pg_signal_backend | true | true | true |
| postgres | service_role | true | true | true |
| postgres | supabase_privileged_role | false | true | true |
| supabase_etl_admin | pg_monitor | false | true | true |
| supabase_etl_admin | pg_read_all_data | false | true | true |
| supabase_etl_admin | supabase_privileged_role | false | true | true |
| supabase_read_only_user | pg_monitor | false | true | true |
| supabase_read_only_user | pg_read_all_data | false | true | true |
| supabase_realtime_admin | anon | false | false | true |
| supabase_realtime_admin | authenticated | false | false | true |
| supabase_realtime_admin | service_role | false | false | true |
| supabase_storage_admin | authenticator | false | false | true |

## Interpretation

- These are direct membership edges, not a transitive closure.
- `inherit_option=false` means the membership is not automatically inherited through that edge; `set_option=true` records that SET ROLE path is available.
- The `authenticator` and `supabase_realtime_admin` edges to API roles are non-inheriting but settable.
- `postgres` has admin-option memberships for anon, authenticated, authenticator, pg_create_subscription, pg_monitor, pg_read_all_data, pg_signal_backend and service_role.
- No conclusion about effective role paths should be drawn from a single edge; compute closure with the per-edge INHERIT/SET semantics and reconcile with role attributes and object ACLs.

## Limits and next step

This is a direct-edge inventory only. It does not capture role attributes, role settings, all effective membership paths, default ACL application, or schema/object privilege closure. Keep role attributes and membership closure as separate bounded evidence artifacts.
