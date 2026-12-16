# Production routine definitions — batch 002

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: schemas public/private, sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 5.
- Method: read-only pg_proc/pg_namespace/pg_language query; definitions via pg_get_functiondef.
- Page size: 5. Total inventory previously counted: 166 routines (58 private, 108 public).

## 1. private.can_access_sponsor_workspace(_area text)

- Owner postgres; plpgsql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_workspace(_area text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean;
begin
 if auth.uid() is null then return false; end if;
 admin:=private.is_active_platform_admin(auth.uid());
 r:=private.current_club_roles();
 if admin or 'chairman'=any(r) then return true; end if;
 if _area='finance' then return 'treasurer'=any(r); end if;
 if _area='media_requests' then return 'media_team'=any(r); end if;
 if _area='secretary_requests' then return 'secretary'=any(r); end if;
 return 'sponsor_lead'=any(r);
end $function$
```

## 2. private.can_manage_club_record(_roles text[], _is_platform_admin boolean, _created_by uuid)

- Owner postgres; plpgsql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.can_manage_club_record(_roles text[], _is_platform_admin boolean, _created_by uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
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

## 3. private.current_club_roles()

- Owner postgres; sql; function; returns text[]
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.current_club_roles()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(array_agg(distinct ra.role_key),array[]::text[])
 from private.role_assignments ra
 join private.account_access aa on aa.user_id=ra.user_id
 join auth.users u on u.id=ra.user_id
 where ra.user_id=auth.uid() and ra.active and aa.status='approved' and u.email_confirmed_at is not null
$function$
```

## 4. private.current_sponsor_record_id()

- Owner postgres; sql; function; returns uuid
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.current_sponsor_record_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.sponsor_record_id
  from private.sponsor_user_links l
  join private.club_records c on c.id=l.sponsor_record_id
  join private.account_access aa on aa.user_id=l.user_id and aa.status='approved'
  join auth.users u on u.id=l.user_id and u.email_confirmed_at is not null
  where l.user_id=auth.uid() and l.active
    and c.record_type='sponsor' and c.publication_status='approved'
  limit 1
$function$
```

## 5. private.enforce_homepage_hero_active_limit()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.enforce_homepage_hero_active_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_count integer;
begin
  perform pg_advisory_xact_lock(hashtext('homepage_hero_slides_max_three'));
  if new.ends_at is null or new.ends_at > now() then
    select count(*) into v_count
    from public.homepage_hero_slides s
    where (s.ends_at is null or s.ends_at > now())
      and s.id is distinct from new.id;
    if v_count >= 3 then
      raise exception 'Maximum of 3 active homepage hero slides';
    end if;
  end if;
  return new;
end
$function$
```

No production writes, grants, revokes or candidate migrations were executed. This page must be reconciled against the protected PostgreSQL 17.11 schema-only export.
