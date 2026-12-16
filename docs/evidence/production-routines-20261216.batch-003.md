# Production routine definitions — batch 003

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: public/private schemas; sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 10.
- Method: read-only pg_proc/pg_namespace/pg_language query; definitions via pg_get_functiondef.
- Page size: 5. Previously counted total: 166 routines (58 private, 108 public).

## 1. private.guard_attendance_fixture_update()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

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

## 2. private.is_active_platform_admin(_user_id uuid)

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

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

## 3. private.kit_can_manage()

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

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

## 4. private.kit_can_read()

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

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

## 5. private.kit_guard_first_aid_update()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL NULL (retain NULL; do not normalize to an empty ACL)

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

## Reconciliation notes

- Raw ACL NULL is preserved as distinct from an explicit ACL array. Determine default function ACL semantics separately; do not interpret NULL as "no access".
- This page includes general production routines and is not limited to marketplace/shop names.
- Reconcile ownership, grants, default ACLs, membership inheritance, schema USAGE and effective EXECUTE against the protected PostgreSQL 17.11 export.
- No production writes, grants, revokes or candidate migrations were executed.
