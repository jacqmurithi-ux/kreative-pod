# Production private function source — batch 15B (offset 8)

Source: PostgreSQL 17.11 catalogue query, 2026-12-16. Eight rows, ordered by name/OID.
Read-only capture. Definitions below are the returned `pg_get_functiondef` text.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 8;
```

## Records

**OID 19540 — private.current_sponsor_record_id()**
Owner postgres; SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres}`; search_path empty.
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

**OID 18620 — private.enforce_homepage_hero_active_limit()**
Owner postgres; SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres}`; search_path empty.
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

**OID 19666 — private.guard_attendance_fixture_update()**
Owner postgres; SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres}`; search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.guard_attendance_fixture_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.record_type = 'fixture'
     and exists (select 1 from public.match_attendance a where a.fixture_id = new.id)
     and (
       (lower(coalesce(new.data->>'match_type','')) not in ('home','home match')
         and lower(coalesce(new.data->>'is_home','false')) not in ('true','1','yes'))
       or lower(coalesce(new.data->>'match_status',new.data->>'status','')) <> 'completed'
     ) then
    raise exception 'A fixture with recorded attendance must remain a completed home match; remove attendance before changing its status or venue type';
  end if;
  return new;
end;
$function$
```

**OID 17763 — private.is_active_platform_admin(_user_id uuid)**
Owner postgres; SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`; search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.is_active_platform_admin(_user_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select _user_id is not null and exists (
    select 1
    from private.platform_admins pa
    join auth.users u on u.id = pa.user_id
    join private.account_access aa on aa.user_id = pa.user_id
    where pa.user_id = _user_id
      and pa.active
      and u.email_confirmed_at is not null
      and aa.status = 'approved'
  );
$function$
```

**OID 20694 — private.kit_can_manage()**
Owner postgres; SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`; search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.kit_can_manage()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(private.is_active_platform_admin(auth.uid()),false)
   or coalesce(private.current_club_roles() && array['admin','chairman','secretary','team_manager']::text[],false)
   or exists(select 1 from public.kit_managers km where km.user_id=auth.uid());
$function$
```

**OID 20695 — private.kit_can_read()**
Owner postgres; SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`; search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.kit_can_read()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(private.kit_can_manage(),false)
   or coalesce(private.current_club_roles() && array['coach','assistant_coach','treasurer','sponsor_lead','media_team']::text[],false)
   or exists(select 1 from public.kit_items ki where ki.custodian_id=auth.uid());
$function$
```

**OID 20704 — private.kit_guard_first_aid_update()**
Owner postgres; SECURITY DEFINER; VOLATILE; ACL NULL (default ACL applies); search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.kit_guard_first_aid_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if coalesce(private.kit_is_coach(),false) and not coalesce(private.kit_can_manage(),false) then
  if new.kit_item_id is distinct from old.kit_item_id or new.item_name is distinct from old.item_name or new.required_qty is distinct from old.required_qty or new.expiry_date is distinct from old.expiry_date then raise exception 'Coaches may only record first aid quantities used'; end if;
  if new.current_qty>old.current_qty then raise exception 'Coaches cannot increase first aid stock'; end if;
  if new.current_qty<old.current_qty then
   insert into public.kit_movements(kit_item_id,action,quantity,recorded_by,notes)
   values(old.kit_item_id,'issued',old.current_qty-new.current_qty,auth.uid(),'First aid supplies used: '||old.item_name||'.');
  end if;
 end if;
 new.updated_at:=now(); return new;
end; $function$
```

**OID 20698 — private.kit_guard_insert()**
Owner postgres; SECURITY DEFINER; VOLATILE; ACL NULL (default ACL applies); search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.kit_guard_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not coalesce(private.kit_can_manage(),false) then raise exception 'Only kit managers and authorized officials can add kit items'; end if;
 if new.quantity_usable + new.quantity_damaged + new.quantity_missing > new.quantity_total then raise exception 'Usable + damaged + missing cannot exceed total'; end if;
 new.updated_at:=now(); new.updated_by:=auth.uid(); return new;
end; $function$
```

## Capture integrity
Eight rows returned. Definitions have been preserved in this artifact. This is one bounded slice only; it does not prove complete private function extraction or independent file checksums.

No writes, grants, revokes, migrations, or candidate SQL execution.
Release NO-GO. PR #1 remains a draft.
