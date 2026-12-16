# Production private function effective EXECUTE checks — batch 15A

Read-only PostgreSQL 17.11 query, 2026-12-16. Scope: first eight private functions alphabetically.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,
 coalesce(p.proacl::text,'NULL (default ACL)') as raw_proacl,
 has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
 has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
 has_function_privilege('service_role',p.oid,'EXECUTE') as service_role_execute,
 has_function_privilege('postgres',p.oid,'EXECUTE') as postgres_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 0;
```

| Function | OID | Raw ACL | anon | authenticated | service_role | postgres |
|---|---:|---|---:|---:|---:|---:|
| blog_can_manage() | 21345 | postgres, authenticated | false | true | false | true |
| blog_set_updated_at() | 21364 | postgres | false | false | false | true |
| can_access_sponsor_agreement(uuid) | 18866 | postgres | false | false | false | true |
| can_access_sponsor_agreement_object(text,text) | 19072 | postgres, authenticated | false | true | false | true |
| can_access_sponsor_mockup(text,text) | 21245 | postgres, authenticated | false | true | false | true |
| can_access_sponsor_workspace(text) | 18850 | postgres | false | false | false | true |
| can_manage_club_record(text[],boolean,uuid) | 17994 | postgres | false | false | false | true |
| current_club_roles() | 17886 | postgres, authenticated | false | true | false | true |

## Limits
These are effective privilege answers for the named roles, not the full transitive privilege proof for arbitrary session identities. Trigger functions may not be directly invoked by API roles even when a role can execute the underlying routine; trigger execution context must be analyzed separately. No conclusion beyond these eight records.

Read-only checks only. No grants/revokes, DDL, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
