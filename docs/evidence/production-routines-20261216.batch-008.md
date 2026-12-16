# Production routine definitions — batch 008

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas; sorted schema/name/identity arguments; LIMIT 5 OFFSET 35.
- Method: pg_get_functiondef and catalog metadata from pg_proc, pg_namespace, pg_language.
- Page size 5; previously counted total 166.

## 1. private.shop_checkout_rate_limit(_ip_hash text)

- Owner postgres; PL/pgSQL; returns boolean; SECURITY DEFINER; VOLATILE; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,service_role=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_checkout_rate_limit(_ip_hash text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_allowed boolean;
begin
 if length(_ip_hash)<>64 or _ip_hash !~ '^[0-9a-f]+$' then return false; end if;
 insert into private.shop_checkout_rate_limits(ip_hash,window_started_at,request_count)
 values(_ip_hash,now(),1)
 on conflict(ip_hash) do update set
   request_count=case when private.shop_checkout_rate_limits.window_started_at<=now()-interval '10 minutes'
     then 1 else private.shop_checkout_rate_limits.request_count+1 end,
   window_started_at=case when private.shop_checkout_rate_limits.window_started_at<=now()-interval '10 minutes'
     then now() else private.shop_checkout_rate_limits.window_started_at end
 returning request_count<=12 into v_allowed;
 delete from private.shop_checkout_rate_limits where window_started_at<now()-interval '1 day';
 return coalesce(v_allowed,false);
end $function$
```

## 2. private.shop_fulfillment_events_immutable()

- Owner postgres; PL/pgSQL; returns trigger; not SECURITY DEFINER; VOLATILE; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_fulfillment_events_immutable()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$ begin raise exception 'Fulfilment history is immutable'; end $function$
```

## 3. private.shop_guard_reserved_stock()

- Owner postgres; PL/pgSQL; returns trigger; SECURITY DEFINER; VOLATILE; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_guard_reserved_stock()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_reserved integer;
begin
 select coalesce(sum(oi.quantity),0)::integer into v_reserved
 from public.shop_order_items oi join public.shop_orders o on o.id=oi.order_id
 where oi.product_id=new.id and o.status='pending_payment' and o.reservation_expires_at>now();
 if new.stock_quantity<v_reserved then
   raise exception 'Stock cannot be reduced below the quantity reserved by pending checkouts';
 end if;
 return new;
end $function$
```

## 4. private.shop_log_stock_movement()

- Owner postgres; PL/pgSQL; returns trigger; SECURITY DEFINER; VOLATILE; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_log_stock_movement()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_reason text; v_order_id uuid; v_type text;
begin
  if tg_op = 'INSERT' then
    if new.stock_quantity > 0 then
      insert into public.shop_stock_movements
        (product_id,movement_type,quantity_change,quantity_before,quantity_after,reason,actor_id)
      values (new.id,'opening_stock',new.stock_quantity,0,new.stock_quantity,
        'Opening stock recorded when product was created',auth.uid());
    end if;
    return new;
  end if;
  if new.stock_quantity is distinct from old.stock_quantity then
    v_reason := nullif(current_setting('app.shop_stock_reason',true),'');
    v_order_id := nullif(current_setting('app.shop_stock_order_id',true),'')::uuid;
    if v_order_id is not null then
      v_type := 'sale'; v_reason := coalesce(v_reason,'Stock deducted after verified payment');
    else
      v_type := 'adjustment'; v_reason := coalesce(v_reason,'Stock quantity updated');
    end if;
    insert into public.shop_stock_movements
      (product_id,movement_type,quantity_change,quantity_before,quantity_after,reason,order_id,actor_id)
    values (new.id,v_type,new.stock_quantity-old.stock_quantity,old.stock_quantity,
      new.stock_quantity,v_reason,v_order_id,auth.uid());
  end if;
  return new;
end $function$
```

## 5. private.shop_mark_fulfilled_impl(_order_id uuid)

- Owner postgres; PL/pgSQL; returns boolean; SECURITY DEFINER; VOLATILE; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_mark_fulfilled_impl(_order_id uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
  if not private.shop_can_manage() then raise exception 'Not authorised'; end if;
  update public.shop_orders set status='fulfilled' where id=_order_id and status='paid';
  if not found then raise exception 'Only paid orders can be marked fulfilled'; end if;
  return true;
end $function$
```

## Notes

- This batch includes the checkout rate limiter and fulfilment/stock functions. It is catalog evidence, not authorization to invoke or change them.
- Raw ACLs retained. Effective privilege, schema USAGE, role inheritance and default ACL reconciliation remain outstanding.
- No production writes, grants, revokes or candidate migrations were executed.
