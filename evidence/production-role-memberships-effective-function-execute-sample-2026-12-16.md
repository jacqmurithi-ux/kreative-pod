# Production role membership and effective function EXECUTE sample — 2026-12-16

Project: KREATIVE POD production `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
Read-only catalogue/privilege inspection. No writes or grant changes.

## Role membership query
```sql
select r.rolname as granted_role, m.rolname as member_role,
 pg_get_userbyid(a.grantor) as grantor,a.admin_option,a.inherit_option,a.set_option
from pg_auth_members a
join pg_roles r on r.oid=a.roleid
join pg_roles m on m.oid=a.member
order by r.rolname,m.rolname;
```

24 membership rows returned. Exact rows:

| Granted role | Member role | Grantor | Admin | Inherit | Set |
|---|---|---|---:|---:|---:|
| anon | authenticator | supabase_admin | false | false | true |
| anon | postgres | supabase_admin | true | true | true |
| anon | supabase_realtime_admin | supabase_admin | false | false | true |
| authenticated | authenticator | supabase_admin | false | false | true |
| authenticated | postgres | supabase_admin | true | true | true |
| authenticated | supabase_realtime_admin | supabase_admin | false | false | true |
| authenticator | postgres | supabase_admin | true | true | true |
| authenticator | supabase_storage_admin | supabase_admin | false | false | true |
| pg_create_subscription | postgres | supabase_admin | true | true | true |
| pg_monitor | postgres | supabase_admin | true | true | true |
| pg_monitor | supabase_etl_admin | supabase_admin | false | true | true |
| pg_monitor | supabase_read_only_user | supabase_admin | false | true | true |
| pg_read_all_data | postgres | supabase_admin | true | true | true |
| pg_read_all_data | supabase_etl_admin | supabase_admin | false | true | true |
| pg_read_all_data | supabase_read_only_user | supabase_admin | false | true | true |
| pg_read_all_settings | pg_monitor | supabase_admin | false | true | true |
| pg_read_all_stats | pg_monitor | supabase_admin | false | true | true |
| pg_signal_backend | postgres | supabase_admin | true | true | true |
| pg_stat_scan_tables | pg_monitor | supabase_admin | false | true | true |
| service_role | authenticator | supabase_admin | false | false | true |
| service_role | postgres | supabase_admin | true | true | true |
| service_role | supabase_realtime_admin | supabase_admin | false | false | true |
| supabase_privileged_role | postgres | supabase_admin | false | true | true |
| supabase_privileged_role | supabase_etl_admin | supabase_admin | false | true | true |

## Effective EXECUTE query (sample, first 16 public functions alphabetically)
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_proacl,
 has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
 has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
 has_function_privilege('service_role',p.oid,'EXECUTE') as service_role_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 16 offset 0;
```

| Function | OID | anon | authenticated | service_role |
|---|---:|---:|---:|---:|
| admin_assign_club_role | 17767 | false | true | true |
| admin_get_audit_events | 17768 | false | true | true |
| admin_list_access_requests | 17765 | false | true | true |
| admin_set_account_status | 17766 | false | true | true |
| blog_can_manage_current_user | 21361 | false | true | true |
| club_donation_finalize_payment | 21889 | false | false | true |
| club_get_financial_summary | 18100 | false | true | true |
| club_get_workspace_bundle | 17934 | false | true | true |
| club_news_can_manage | 21097 | false | true | true |
| club_news_delete | 21101 | false | true | true |
| club_news_manage_list | 21099 | false | true | true |
| club_news_public_list | 21098 | true | true | true |
| club_news_save | 21107 | false | true | true |
| club_save_record | 17935 | false | true | true |
| club_set_publication_status | 17936 | false | true | true |
| coach_get_dashboard | 18151 | false | true | true |

## Interpretation boundaries
- The role membership query preserves grantor and PostgreSQL 17 membership options. It is a role graph edge list, not a complete computed transitive closure.
- The effective privilege query is a sample only (first 16 alphabetically), not a complete public/private function privilege matrix.
- Function ACLs/default ACLs and membership paths must be combined with the correct session role semantics before claiming effective rights for a user/session.
- Earlier query sample for private functions showed trigger routines with NULL proacl and has_function_privilege true for anon/authenticated/service_role; trigger invocation and direct EXECUTE semantics need careful object-kind context. No privilege conclusion is drawn from that sample.

## Outstanding
- Full effective EXECUTE matrix for every function in public/private schemas.
- Public function pagination exhaustion and exact reconstructable definitions for all pages.
- Bounded dependencies, extension-owned object inventory, client-side PostgreSQL 17.11 schema-only dump, baseline reconstruction, candidate SQL reconciliation, replay/integration tests, and independent SHA-256 manifest.
- No production writes, grants, revokes, migrations, or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
