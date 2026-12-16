# Production trigger and trigger-function evidence — batch 01

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Method: read-only PostgreSQL catalog query through the Supabase SQL connector.
- Scope: all non-internal triggers on relations with `kp_` or `shop_` prefixes across schemas.
- Result: 7 rows. All have enabled code `O` (enabled origin trigger).
- Limitation: this is not a complete dependency manifest or full schema dump. Function ACLs, default ACLs, inherited grants, and references outside the displayed definitions require separate reconciliation.

## Query

```sql
select
  n.nspname as schema_name,
  c.relname as relation_name,
  t.tgname as trigger_name,
  pg_get_userbyid(p.proowner) as function_owner,
  pn.nspname as function_schema,
  p.proname as function_name,
  t.tgenabled as enabled_code,
  pg_get_triggerdef(t.oid, true) as trigger_definition,
  pg_get_functiondef(p.oid) as function_definition
from pg_trigger t
join pg_class c on c.oid=t.tgrelid
join pg_namespace n on n.oid=c.relnamespace
join pg_proc p on p.oid=t.tgfoid
join pg_namespace pn on pn.oid=p.pronamespace
where not t.tgisinternal
  and (left(c.relname,3)='kp_' or left(c.relname,5)='shop_')
order by n.nspname,c.relname,t.tgname;
```

## Exact returned trigger and function definitions

### 1. public.kp_product_variants — kp_variant_inventory_initialize

- Function: `private.kp_initialize_variant_inventory()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER kp_variant_inventory_initialize AFTER INSERT ON kp_product_variants FOR EACH ROW EXECUTE FUNCTION private.kp_initialize_variant_inventory()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.kp_initialize_variant_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values(new.id,0,0) on conflict (variant_id) do nothing; return new; end; $function$
```

### 2. public.shop_fulfillment_events — shop_fulfillment_events_no_change

- Function: `private.shop_fulfillment_events_immutable()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_fulfillment_events_no_change BEFORE DELETE OR UPDATE ON shop_fulfillment_events FOR EACH ROW EXECUTE FUNCTION private.shop_fulfillment_events_immutable()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_fulfillment_events_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin raise exception 'Fulfilment history is immutable'; end $function$
```

### 3. public.shop_orders — shop_orders_estimated_fulfillment_dates

- Function: `private.shop_set_estimated_fulfillment_dates()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_orders_estimated_fulfillment_dates BEFORE INSERT OR UPDATE OF status, paid_at ON shop_orders FOR EACH ROW EXECUTE FUNCTION private.shop_set_estimated_fulfillment_dates()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_set_estimated_fulfillment_dates()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_custom boolean := false;
  v_paid_date date;
begin
  if new.status='paid' and (tg_op='INSERT' or old.status is distinct from 'paid') then
    v_paid_date := (coalesce(new.paid_at,now()) at time zone 'Africa/Nairobi')::date;
    select exists(
      select 1 from public.shop_order_items i
      join public.shop_products p on p.id=i.product_id
      where i.order_id=new.id and coalesce(p.customization_enabled,false)=true
    ) into v_custom;
    if new.fulfillment='pickup' then
      new.estimated_ready_date := public.shop_add_business_days(v_paid_date,case when v_custom then 5 else 1 end);
      new.estimated_dispatch_date := null;
      new.estimated_delivery_from := null;
      new.estimated_delivery_to := null;
    else
      new.estimated_dispatch_date := public.shop_add_business_days(v_paid_date,case when v_custom then 5 else 1 end);
      new.estimated_ready_date := new.estimated_dispatch_date;
      new.estimated_delivery_from := public.shop_add_business_days(new.estimated_dispatch_date,2);
      new.estimated_delivery_to := public.shop_add_business_days(new.estimated_dispatch_date,5);
    end if;
  end if;
  return new;
end $function$
```

### 4. public.shop_products — shop_products_audit_fields

- Function: `private.shop_set_product_audit_fields()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_products_audit_fields BEFORE INSERT OR UPDATE ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_set_product_audit_fields()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_set_product_audit_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
 if tg_op='INSERT' then
   new.created_by := auth.uid();
 elsif new.created_by is distinct from old.created_by then
   raise exception 'created_by is immutable after product creation';
 end if;
 new.updated_by := auth.uid();
 new.updated_at := clock_timestamp();
 return new;
end $function$
```

### 5. public.shop_products — shop_products_reserved_stock_guard

- Function: `private.shop_guard_reserved_stock()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_products_reserved_stock_guard BEFORE UPDATE OF stock_quantity ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_guard_reserved_stock()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_guard_reserved_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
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

### 6. public.shop_products — shop_products_stock_movement_log

- Function: `private.shop_log_stock_movement()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_products_stock_movement_log AFTER INSERT OR UPDATE OF stock_quantity ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_log_stock_movement()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_log_stock_movement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_reason text;
  v_order_id uuid;
  v_type text;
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
      v_type := 'sale';
      v_reason := coalesce(v_reason,'Stock deducted after verified payment');
    else
      v_type := 'adjustment';
      v_reason := coalesce(v_reason,'Stock quantity updated');
    end if;
    insert into public.shop_stock_movements
      (product_id,movement_type,quantity_change,quantity_before,quantity_after,reason,order_id,actor_id)
    values (new.id,v_type,new.stock_quantity-old.stock_quantity,old.stock_quantity,
      new.stock_quantity,v_reason,v_order_id,auth.uid());
  end if;
  return new;
end $function$
```

### 7. public.shop_stock_movements — shop_stock_movements_no_update

- Function: `private.shop_stock_movements_immutable()`
- Owner: `postgres`
- Enabled: `O`

Trigger:
```sql
CREATE TRIGGER shop_stock_movements_no_update BEFORE DELETE OR UPDATE ON shop_stock_movements FOR EACH ROW EXECUTE FUNCTION private.shop_stock_movements_immutable()
```

Function:
```sql
CREATE OR REPLACE FUNCTION private.shop_stock_movements_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  raise exception 'Stock movement history is immutable';
end $function$
```

## Reconciliation observations

- All seven trigger functions are in schema `private` and owned by `postgres`.
- Two trigger functions are SECURITY DEFINER: `kp_initialize_variant_inventory`, `shop_guard_reserved_stock`, and `shop_log_stock_movement` (three total).
- All seven definitions set an empty search path. The three SECURITY DEFINER functions still require owner/ACL, effective EXECUTE, caller authorization, and referenced-object qualification review.
- The shop order trigger calls `public.shop_add_business_days`; this is a function dependency to include in a bounded routine dependency manifest.
- Shop stock trigger writes to `public.shop_stock_movements`; this is a relation dependency.
- This trigger inventory does not include internal FK triggers and does not prove the complete dependency closure of PL/pgSQL function bodies.

## Evidence boundary

This is a committed catalog evidence snapshot, not a migration. No production data or schema was changed. Reconcile the exact definitions against the protected PostgreSQL 17.11 schema-only export before baseline reconstruction.
