# Production routine definitions — batch 004

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: public/private schemas, sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 15.
- Method: read-only pg_proc/pg_namespace/pg_language query; definitions via pg_get_functiondef.
- Page size: 5. Previously counted total: 166 routines (58 private, 108 public).

## 1. private.kit_guard_insert()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL NULL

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

## 2. private.kit_guard_item_update()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL NULL

```sql
CREATE OR REPLACE FUNCTION private.kit_guard_item_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_manager boolean:=coalesce(private.kit_can_manage(),false);
declare v_coach boolean:=coalesce(private.kit_is_coach(),false);
declare v_custodian boolean:=old.custodian_id=auth.uid();
declare v_action text;
declare v_qty integer;
begin
 if auth.uid() is null or not (v_manager or v_coach or v_custodian) then raise exception 'You cannot update this kit item'; end if;
 if not v_manager and v_coach then
  if new.quantity_total is distinct from old.quantity_total then raise exception 'Coaches cannot change total quantity'; end if;
  if new.custodian_id is distinct from old.custodian_id then raise exception 'Coaches cannot reassign custodians'; end if;
  if new.category is distinct from old.category or new.name is distinct from old.name or new.colour is distinct from old.colour or new.usage_type is distinct from old.usage_type or new.notes is distinct from old.notes then raise exception 'Coaches can only update status and usable/damaged/missing quantities'; end if;
 elsif not v_manager and v_custodian then
  if new.quantity_total is distinct from old.quantity_total or new.custodian_id is distinct from old.custodian_id or new.category is distinct from old.category or new.name is distinct from old.name or new.colour is distinct from old.colour or new.usage_type is distinct from old.usage_type or new.notes is distinct from old.notes then raise exception 'Custodians can only update status and quantities for assigned items'; end if;
 end if;
 if new.quantity_usable+new.quantity_damaged+new.quantity_missing>new.quantity_total then raise exception 'Usable + damaged + missing cannot exceed total'; end if;
 new.updated_at:=now(); new.updated_by:=auth.uid();
 if v_coach and coalesce(current_setting('app.kit_manual_movement',true),'false') <> 'true' then
  v_qty:=greatest(1,abs(new.quantity_missing-old.quantity_missing),abs(new.quantity_damaged-old.quantity_damaged),abs(new.quantity_usable-old.quantity_usable));
  if new.quantity_missing>old.quantity_missing then v_action:='lost';
  elsif new.quantity_damaged>old.quantity_damaged or new.status in ('needs_repair','unusable') and old.status is distinct from new.status then v_action:='damaged';
  elsif new.quantity_damaged<old.quantity_damaged or old.status in ('needs_repair','unusable') and new.status in ('good','fair') then v_action:='repaired';
  elsif new.quantity_usable<old.quantity_usable then v_action:='issued';
  elsif new.quantity_usable>old.quantity_usable then v_action:='returned';
  else v_action:='returned'; end if;
  insert into public.kit_movements(kit_item_id,action,quantity,recorded_by,notes)
  values(old.id,v_action,v_qty,auth.uid(),'Automatic audit from coach kit update.');
 end if;
 return new;
end; $function$
```

## 3. private.kit_guard_movement()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL NULL

```sql
CREATE OR REPLACE FUNCTION private.kit_guard_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not coalesce(private.kit_is_writer(),false) then raise exception 'You cannot record kit movements'; end if;
 new.recorded_by:=auth.uid(); new.recorded_at:=now(); return new;
end; $function$
```

## 4. private.kit_is_coach()

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kit_is_coach()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select coalesce(private.current_club_roles() && array['coach','assistant_coach']::text[],false); $function$
```

## 5. private.kit_is_writer()

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kit_is_writer()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select coalesce(private.kit_can_manage(),false) or coalesce(private.kit_is_coach(),false); $function$
```

## Reconciliation notes

Raw ACL NULL is preserved exactly; it is not an empty ACL. Effective EXECUTE and default ACL semantics require separate reconciliation. No production writes, grants, revokes or candidate migrations were executed.
