# Production routine definitions — batch 005

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: public/private schemas, sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 20.
- Method: read-only pg_proc/pg_namespace/pg_language query; definitions via pg_get_functiondef.
- Page size: 5. Previously counted total: 166 routines (58 private, 108 public).

## 1. private.kit_notify_attention()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL NULL

```sql
CREATE OR REPLACE FUNCTION private.kit_notify_attention()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if tg_table_name='kit_movements' then
  if new.action in ('lost','damaged') then
   insert into public.kit_alerts(kit_item_id,alert_type,message)
   values(new.kit_item_id,case when new.action='lost' then 'missing' else 'damaged' end,
     case when new.action='lost' then 'Kit reported lost ('||new.quantity||').' else 'Kit reported damaged ('||new.quantity||').' end);
  end if;
 elsif tg_table_name='kit_items' then
  if new.status='unusable' and not exists(select 1 from public.kit_alerts a where a.kit_item_id=new.id and a.alert_type='unusable' and a.resolved_at is null) then
   insert into public.kit_alerts(kit_item_id,alert_type,message) values(new.id,'unusable','Item marked unusable: '||new.name||'.');
  end if;
  if new.quantity_missing>0 and not exists(select 1 from public.kit_alerts a where a.kit_item_id=new.id and a.alert_type='missing' and a.resolved_at is null) then
   insert into public.kit_alerts(kit_item_id,alert_type,message) values(new.id,'missing','Missing quantity reported for '||new.name||': '||new.quantity_missing||'.');
  end if;
 elsif tg_table_name='first_aid_items' then
  if new.current_qty<new.required_qty and not exists(select 1 from public.kit_alerts a where a.kit_item_id=new.kit_item_id and a.alert_type='first_aid_incomplete' and a.message like '%'||new.item_name||'%' and a.resolved_at is null) then
   insert into public.kit_alerts(kit_item_id,alert_type,message) values(new.kit_item_id,'first_aid_incomplete','First aid item below required quantity: '||new.item_name||'.');
  end if;
  if new.expiry_date is not null and new.expiry_date<current_date and not exists(select 1 from public.kit_alerts a where a.kit_item_id=new.kit_item_id and a.alert_type='first_aid_expired' and a.message like '%'||new.item_name||'%' and a.resolved_at is null) then
   insert into public.kit_alerts(kit_item_id,alert_type,message) values(new.kit_item_id,'first_aid_expired','Expired first aid item: '||new.item_name||'.');
  end if;
 end if;
 return new;
end;
$function$
```

## 2. private.kp_adjust_variant_inventory(p_variant_id uuid, p_delta integer, p_reason text)

- Owner postgres; plpgsql; function; returns jsonb
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kp_adjust_variant_inventory(p_variant_id uuid, p_delta integer, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_variant public.kp_product_variants%rowtype; v_qty integer;
begin
 if v_actor is null then raise exception 'authentication required' using errcode='28000'; end if;
 if p_delta=0 or p_delta is null then raise exception 'non-zero quantity change required' using errcode='22023'; end if;
 if p_reason is null or char_length(btrim(p_reason))<4 or char_length(p_reason)>500 then raise exception 'a reason of 4 to 500 characters is required' using errcode='22023'; end if;
 select * into v_variant from public.kp_product_variants where id=p_variant_id for update;
 if not found then raise exception 'variant not found' using errcode='P0002'; end if;
 if not (private.kp_is_creator_member(v_variant.creator_id) or private.kp_is_marketplace_admin()) then raise exception 'creator membership required' using errcode='42501'; end if;
 insert into public.kp_variant_inventory(variant_id) values(p_variant_id) on conflict(variant_id) do nothing;
 update public.kp_variant_inventory set quantity_on_hand=quantity_on_hand+p_delta,updated_at=now() where variant_id=p_variant_id and quantity_on_hand+p_delta>=quantity_reserved returning quantity_on_hand into v_qty;
 if not found then raise exception 'quantity cannot fall below reserved stock' using errcode='23514'; end if;
 insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,actor_user_id,reason) values(p_variant_id,case when p_delta>0 then 'restock' else 'adjustment' end,p_delta,v_actor,btrim(p_reason));
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details) values(v_actor,'inventory_adjusted','product_variant',p_variant_id,jsonb_build_object('delta',p_delta,'quantity_on_hand',v_qty,'reason',btrim(p_reason)));
 return jsonb_build_object('variant_id',p_variant_id,'quantity_on_hand',v_qty);
end; $function$
```

## 3. private.kp_initialize_variant_inventory()

- Owner postgres; plpgsql; function; returns trigger
- SECURITY DEFINER; VOLATILE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kp_initialize_variant_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values(new.id,0,0) on conflict (variant_id) do nothing; return new; end; $function$
```

## 4. private.kp_is_creator_member(p_creator_id uuid)

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kp_is_creator_member(p_creator_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id = p_creator_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
  );
$function$
```

## 5. private.kp_is_marketplace_admin()

- Owner postgres; sql; function; returns boolean
- SECURITY DEFINER; STABLE; not strict; parallel unsafe
- Configuration search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.kp_is_marketplace_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from private.kp_marketplace_admins a
    where a.user_id = (select auth.uid()) and a.active
  );
$function$
```

## Reconciliation notes

Raw ACL NULL is preserved for kit_notify_attention. This batch includes both existing club inventory routines and KREATIVE POD marketplace routines. Reconcile against the protected PostgreSQL 17.11 export. No production writes, grants, revokes or candidate migrations were executed.
