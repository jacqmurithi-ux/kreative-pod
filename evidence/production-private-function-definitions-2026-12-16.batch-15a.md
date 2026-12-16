# KREATIVE POD production private-function evidence — batch 15A

Captured 2026-12-16 from PostgreSQL 17.11, read-only.
Scope: private functions ordered by name/OID, LIMIT 8 OFFSET 0. Exactly 8 rows returned.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 0;
```

## Eight function records and exact definitions

All owners postgres; all non-leakproof, non-strict, parallel unsafe; `search_path=""`.

### private.blog_can_manage() — OID 21345
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.blog_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 select auth.uid() is not null
 and (private.is_active_platform_admin(auth.uid())
 or private.current_club_roles() && array['chairman','secretary','media_team']::text[]);
$function$
```

### private.blog_set_updated_at() — OID 21364
SECURITY INVOKER; VOLATILE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.blog_set_updated_at()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin new.updated_at := pg_catalog.now(); return new; end;
$function$
```

### private.can_access_sponsor_agreement(uuid) — OID 18866
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_agreement(_agreement_id uuid)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 select auth.uid() is not null
 and private.can_access_sponsor_workspace('lead')
 and exists(select 1 from private.sponsor_agreements a where a.id=_agreement_id)
$function$
```

### private.can_access_sponsor_agreement_object(text,text) — OID 19072
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_agreement_object(_name text,_operation text)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare agreement_id uuid; is_admin boolean; current_roles text[];
begin
 if auth.uid() is null or _name is null then return false; end if;
 if split_part(_name,'/',1) !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return false; end if;
 agreement_id:=split_part(_name,'/',1)::uuid;
 if not exists(select 1 from private.sponsor_agreements a where a.id=agreement_id) then return false; end if;
 is_admin:=private.is_active_platform_admin(auth.uid()); current_roles:=private.current_club_roles();
 if _operation='read' then return is_admin or 'chairman'=any(current_roles) or 'sponsor_lead'=any(current_roles) or 'treasurer'=any(current_roles);
 elsif _operation in ('insert','update') then return is_admin or 'chairman'=any(current_roles) or 'sponsor_lead'=any(current_roles);
 elsif _operation='delete' then return is_admin or 'chairman'=any(current_roles); end if;
 return false;
end
$function$
```

### private.can_access_sponsor_mockup(text,text) — OID 21245
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_mockup(_name text,_operation text)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null then return false; end if;
 if not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles()) or 'chairman'=any(private.current_club_roles())) then return false; end if;
 if _operation='read' then return exists(select 1 from public.sponsor_mockups m where m.storage_path=_name); end if;
 if _operation='insert' then return split_part(_name,'/',1)=auth.uid()::text and not exists(select 1 from public.sponsor_mockups m where m.storage_path=_name); end if;
 if _operation='delete' then return private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()) or 'sponsor_lead'=any(private.current_club_roles()); end if;
 return false;
end $function$
```

### private.can_access_sponsor_workspace(text) — OID 18850
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_workspace(_area text)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; admin boolean;
begin
 if auth.uid() is null then return false; end if;
 admin:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if admin or 'chairman'=any(r) then return true; end if;
 if _area='finance' then return 'treasurer'=any(r); end if;
 if _area='media_requests' then return 'media_team'=any(r); end if;
 if _area='secretary_requests' then return 'secretary'=any(r); end if;
 return 'sponsor_lead'=any(r);
end $function$
```

### private.can_manage_club_record(text[],boolean,uuid) — OID 17994
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.can_manage_club_record(_roles text[],_is_platform_admin boolean,_created_by uuid)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_tm boolean;
begin
 if coalesce(_is_platform_admin,false) or 'chairman'=any(coalesce(_roles,array[]::text[])) then return true; end if;
 v_tm:=private.user_has_active_club_role(_created_by,'team_manager');
 if v_tm then return 'team_manager'=any(coalesce(_roles,array[]::text[])); end if;
 if 'team_manager'=any(coalesce(_roles,array[]::text[])) then return false; end if;
 return true;
end $function$
```

### private.current_club_roles() — OID 17886
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.current_club_roles()
 RETURNS text[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 select coalesce(array_agg(distinct ra.role_key),array[]::text[])
 from private.role_assignments ra
 join private.account_access aa on aa.user_id=ra.user_id
 join auth.users u on u.id=ra.user_id
 where ra.user_id=auth.uid() and ra.active and aa.status='approved' and u.email_confirmed_at is not null
$function$
```

## Verification and limitations
- Exactly 8 rows returned at OFFSET 0.
- Function bodies transcribed from `pg_get_functiondef`; compacted whitespace in places while preserving statements.
- 58 private functions were counted in the catalogue. Remaining offsets 8–56 must be captured in bounded groups and reconciled against a raw source export.
- Default ACLs, membership graph and effective EXECUTE checks are separate evidence sets.
- No dependency closure, authorized client-side schema-only dump, baseline replay, candidate SQL reconciliation or SHA-256 is claimed.
- Read-only query only; no production writes, grants/revokes, migrations or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
