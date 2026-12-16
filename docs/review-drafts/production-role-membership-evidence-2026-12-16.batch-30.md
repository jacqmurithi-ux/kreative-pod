# Production complete role-membership edge capture — batch 30

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Read-only catalogue query; no application data or production writes.

## Exact query

```sql
select m.member::regrole as member_role,
       m.roleid::regrole as granted_role,
       m.admin_option,m.inherit_option,m.set_option
from pg_auth_members m
order by m.member::regrole::text,m.roleid::regrole::text;
```

## Complete returned membership edge set

Interpretation: member_role is the role receiving granted_role.

| Member | Granted role | ADMIN | INHERIT | SET |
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

Returned total: 24 membership edges.

## Scope and limits

This is the complete edge set returned by the unfiltered `pg_auth_members` query at capture time. It records direct memberships only. Recursive membership paths and per-object effective privilege evaluation remain separate work. Role attributes and role existence should be retained alongside this file in the baseline. No SHA-256 checksum is asserted.