# Production schema, function ACL, role membership and default-privilege evidence — batch 29

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- All queries were read-only catalogue SELECTs. No application rows queried and no production writes.

## A. Schema ACLs

Query:

```sql
select n.nspname schema_name,pg_get_userbyid(n.nspowner) owner_name,
       coalesce(gr.rolname,'PUBLIC') grantee,x.privilege_type,x.is_grantable
from pg_namespace n
cross join lateral aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) x
left join pg_roles gr on gr.oid=x.grantee
where n.nspname in ('public','private','auth')
order by n.nspname,grantee,x.privilege_type;
```

Returned rows, grouped:

- `public`, owner `pg_database_owner`: PUBLIC USAGE; anon USAGE; authenticated USAGE; pg_database_owner CREATE and USAGE; postgres USAGE; service_role USAGE. No grant options.
- `private`, owner `postgres`: authenticated USAGE; postgres CREATE and USAGE; service_role USAGE. No grant options.
- `auth`, owner `supabase_admin`: anon/authenticated/dashboard_user/postgres/service_role/supabase_admin/supabase_auth_admin have USAGE; dashboard_user, supabase_admin and supabase_auth_admin also have CREATE. No grant options.

## B. Function EXECUTE ACLs — seven private marketplace functions

Query:

```sql
select p.oid::regprocedure function_identity,n.nspname schema_name,p.proname,
       pg_get_userbyid(p.proowner) owner_name,p.prosecdef security_definer,
       p.proconfig,coalesce(gr.rolname,'PUBLIC') grantee,
       x.privilege_type,x.is_grantable
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
cross join lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x
left join pg_roles gr on gr.oid=x.grantee
where n.nspname='private' and p.proname like 'kp_%'
order by p.proname,grantee,x.privilege_type;
```

Seven functions returned; each is owned by `postgres`, SECURITY DEFINER, and has `search_path=""` in `proconfig`. EXECUTE was returned for `postgres` and `authenticated` on the six callable helper/operation functions. `kp_initialize_variant_inventory()` returned EXECUTE for postgres only. No PUBLIC or anon EXECUTE row was returned. All grants were non-grantable.

Identities:
- `private.kp_adjust_variant_inventory(uuid,integer,text)`
- `private.kp_initialize_variant_inventory()`
- `private.kp_is_creator_member(uuid)`
- `private.kp_is_marketplace_admin()`
- `private.kp_review_creator_application(uuid,text,text,text)`
- `private.kp_review_product(uuid,text,text)`
- `private.kp_submit_product_for_review(uuid)`

## C. Role membership edges

Query:

```sql
select r.rolname member_role,pg_get_userbyid(m.roleid) granted_role,
       m.admin_option,m.inherit_option,m.set_option
from pg_auth_members m join pg_roles r on r.oid=m.member
where r.rolname in ('anon','authenticated','service_role','postgres',
 'supabase_admin','dashboard_user','supabase_auth_admin','pg_database_owner')
   or pg_get_userbyid(m.roleid) in ('anon','authenticated','service_role','postgres',
 'supabase_admin','dashboard_user','supabase_auth_admin','pg_database_owner')
order by member_role,granted_role;
```

Returned edges (member_role receives granted_role):
- authenticator -> anon, authenticated, service_role; INHERIT false, SET true, ADMIN false.
- postgres -> anon, authenticated, authenticator, pg_create_subscription, pg_monitor, pg_read_all_data, pg_signal_backend, service_role; INHERIT true, SET true, ADMIN true.
- postgres -> supabase_privileged_role; INHERIT true, SET true, ADMIN false.
- supabase_realtime_admin -> anon, authenticated, service_role; INHERIT false, SET true, ADMIN false.

This is the returned filtered membership edge set, not a full recursive closure over every role in the cluster. The query must be expanded to all role edges before claiming complete effective privileges.

## D. Default privileges — captured query and critical limitation

Query:

```sql
select d.defaclrole::regrole creator_role,n.nspname schema_name,
       coalesce(d.defaclobjtype::text,'') object_type,
       coalesce(gr.rolname,'PUBLIC') grantee,
       x.privilege_type,x.is_grantable
from pg_default_acl d
left join pg_namespace n on n.oid=d.defaclnamespace
cross join lateral aclexplode(d.defaclacl) x
left join pg_roles gr on gr.oid=x.grantee
where n.nspname in ('public','private') or d.defaclnamespace=0
order by creator_role,schema_name,object_type,grantee,x.privilege_type;
```

The query returned default ACL rows for creator roles `supabase_admin` and `postgres` in `public`. It showed function EXECUTE and relation/sequence privilege records for anon, authenticated, postgres and service_role. The captured result was lengthy and is not transcribed row-for-row in this artifact; therefore this is not yet an exact default-privilege manifest. It also does not prove the full applicable creator-role/schema matrix. A bounded follow-up must emit one creator role and object class per query, preserving every ACL row and the `defaclacl` raw value.

## Completeness boundary

- Schema ACLs for public/private/auth are captured in grouped form.
- Seven private marketplace function EXECUTE ACLs are captured.
- Role membership output is filtered, not a complete recursive graph.
- Default ACL output is incomplete as a durable exact manifest and requires bounded raw follow-up.
- This batch does not include sequence object ownership/ACLs, dependencies, extensions, exact function bodies, or verbatim policy expression export.
- No SHA-256 checksum is asserted.