# Default ACL raw captures — batch 33

Capture date: 2026-12-16. Project `owvvimydkjsjlrmnzvdi`. Branch `fix/production-baseline-reconciliation`.
Read-only catalogue queries; no production writes.

## Query — creator role postgres

```sql
select d.defaclrole::regrole creator_role,
       coalesce(n.nspname,'<all schemas>') schema_name,
       d.defaclobjtype object_type,d.defaclacl::text raw_acl
from pg_default_acl d
left join pg_namespace n on n.oid=d.defaclnamespace
where d.defaclrole=(select oid from pg_roles where rolname='postgres')
order by schema_name,object_type;
```

Exact returned rows:
- postgres / public / S: `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}`
- postgres / public / f: `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
- postgres / public / r: `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}`
- postgres / storage / S: `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}`
- postgres / storage / f: `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
- postgres / storage / r: `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}`

## Query — creator role supabase_admin

```sql
select d.defaclrole::regrole creator_role,
       coalesce(n.nspname,'<all schemas>') schema_name,
       d.defaclobjtype object_type,d.defaclacl::text raw_acl
from pg_default_acl d
left join pg_namespace n on n.oid=d.defaclnamespace
where d.defaclrole=(select oid from pg_roles where rolname='supabase_admin')
order by schema_name,object_type;
```

Exact returned rows:
- supabase_admin / cron / S: `{postgres=r*w*U*/supabase_admin}`
- supabase_admin / cron / f: `{postgres=X*/supabase_admin}`
- supabase_admin / cron / r: `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}`
- supabase_admin / extensions / S: `{postgres=r*w*U*/supabase_admin}`
- supabase_admin / extensions / f: `{postgres=X*/supabase_admin}`
- supabase_admin / extensions / r: `{postgres=a*r*w*d*D*x*t*m*/supabase_admin}`
- supabase_admin / graphql / S: `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}`
- supabase_admin / graphql / f: `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}`
- supabase_admin / graphql / r: `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}`
- supabase_admin / graphql_public / S: `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}`
- supabase_admin / graphql_public / f: `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}`
- supabase_admin / graphql_public / r: `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}`
- supabase_admin / public / S: `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}`
- supabase_admin / public / f: `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}`
- supabase_admin / public / r: `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}`
- supabase_admin / realtime / S: `{postgres=rwU/supabase_admin,dashboard_user=rwU/supabase_admin}`
- supabase_admin / realtime / f: `{postgres=X/supabase_admin,dashboard_user=X/supabase_admin}`
- supabase_admin / realtime / r: `{postgres=a*r*wdDxtm/supabase_admin,dashboard_user=arwdDxtm/supabase_admin}`

## Scope limits

These are exact raw default ACL strings returned for the two observed creator roles. They are not proof that these are the only creator roles relevant to every future migration. The public schema entries are relevant to marketplace-created objects; other schemas are retained as role-wide context. No private-schema default ACL row was returned for either creator role. Creator-role inventory and migration execution identities must still be reconciled before baseline claims.