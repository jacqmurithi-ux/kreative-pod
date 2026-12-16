# Production routine definitions — batch 024

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: deterministic ordinal page 111–115, ordered by schema, routine name, identity arguments and OID.
- Exactly five rows returned. Full pg_get_functiondef bodies persisted.

## 111. public.shop_add_business_days(_start date, _days integer)
Owner postgres; PL/pgSQL; returns date; STABLE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_add_business_days(_start date, _days integer)
 RETURNS date
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_date date := _start;
  v_count integer := 0;
begin
  if _days < 0 or _days > 60 then raise exception 'Business-day offset is outside the supported range'; end if;
  while v_count < _days loop
    v_date := v_date + 1;
    if extract(isodow from v_date) <> 7
       and not exists(select 1 from public.shop_kenya_public_holidays h where h.holiday_date=v_date) then
      v_count := v_count + 1;
    end if;
  end loop;
  return v_date;
end $function$
```

## 112. public.shop_adjust_stock(_product_id uuid, _quantity_change integer, _reason text)
Owner postgres; SQL; returns integer; VOLATILE; not SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_adjust_stock(_product_id uuid, _quantity_change integer, _reason text)
 RETURNS integer
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.shop_adjust_stock_impl(_product_id,_quantity_change,_reason);
$function$
```

## 113. public.shop_checkout_rate_limit(_ip_hash text)
Owner postgres; SQL; returns boolean; VOLATILE; not SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_checkout_rate_limit(_ip_hash text)
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.shop_checkout_rate_limit(_ip_hash);
$function$
```

## 114. public.shop_create_order(_items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_create_order(_items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_order public.shop_orders%rowtype; v_item jsonb; v_product public.shop_products%rowtype; v_qty integer;
 v_total numeric(12,2):=0; v_product_id uuid; v_available integer; v_size text;
 v_custom_name text; v_custom_number text; v_customize boolean; v_custom_fee numeric(12,2);
begin
 if jsonb_typeof(_items)<>'array' or jsonb_array_length(_items)<1 or jsonb_array_length(_items)>20 then raise exception 'Invalid basket'; end if;
 if length(btrim(coalesce(_customer_name,''))) not between 2 and 160 or length(btrim(coalesce(_customer_email,''))) not between 5 and 254 or _customer_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}$' or length(btrim(coalesce(_customer_phone,''))) not between 7 and 32 then raise exception 'Valid customer name, email and phone are required'; end if;
 if _fulfillment not in ('pickup','delivery') then raise exception 'Invalid fulfillment method'; end if;
 if _fulfillment='delivery' and length(btrim(coalesce(_delivery_details,'')))<5 then raise exception 'Delivery details are required'; end if;
 if (select count(*) from public.shop_orders where customer_email=lower(btrim(_customer_email)) and status='pending_payment' and reservation_expires_at>now())>=3 then raise exception 'Too many active checkout reservations for this email; please complete or wait for an existing checkout to expire'; end if;
 if exists(select 1 from jsonb_array_elements(_items) a group by a.value->>'product_id',coalesce(a.value->>'size',''),coalesce(a.value->>'custom_name',''),coalesce(a.value->>'custom_number','') having count(*)>1) then raise exception 'Duplicate basket item'; end if;
 for v_item in select value from jsonb_array_elements(_items) order by value->>'product_id' loop
  if coalesce(v_item->>'product_id','') !~* '^[0-9a-f-]{36}$' then raise exception 'Invalid product'; end if;
  v_product_id:=(v_item->>'product_id')::uuid; v_qty:=(v_item->>'quantity')::integer;
  v_size:=nullif(btrim(v_item->>'size'),''); v_custom_name:=nullif(btrim(v_item->>'custom_name'),'');
  v_custom_number:=nullif(btrim(v_item->>'custom_number'),''); v_customize:=coalesce((v_item->>'customize')::boolean,false);
  if v_qty<1 or v_qty>50 then raise exception 'Invalid quantity'; end if;
  select * into v_product from public.shop_products where id=v_product_id and active for update;
  if not found then raise exception 'A selected item is unavailable'; end if;
  if cardinality(v_product.size_options)>0 and (v_size is null or not (v_size=any(v_product.size_options))) then raise exception 'Choose an available size for %',v_product.name; end if;
  if cardinality(v_product.size_options)=0 and v_size is not null then raise exception 'This product does not offer size selection'; end if;
  if v_customize then
   if not v_product.customization_enabled then raise exception 'Personalisation is not available for %',v_product.name; end if;
   if v_custom_name is null and v_custom_number is null then raise exception 'Enter a name, a number, or both for personalisation'; end if;
   if v_custom_name is not null and length(v_custom_name)>10 then raise exception 'Personalised name must be no more than 10 characters'; end if;
   if v_custom_number is not null and v_custom_number !~ '^[0-9]{1,2}$' then raise exception 'Personalised number must contain one or two digits'; end if;
   v_custom_fee:=v_product.customization_fee_kes;
  else
   if v_custom_name is not null or v_custom_number is not null then raise exception 'Personalisation details require the Custom option'; end if;
   v_custom_fee:=0;
  end if;
  select coalesce(sum(oi.quantity),0)::integer into v_available from public.shop_order_items oi join public.shop_orders o on o.id=oi.order_id where oi.product_id=v_product_id and o.status='pending_payment' and o.reservation_expires_at>now();
  if v_product.stock_quantity-v_available < (select sum((elem.value->>'quantity')::integer) from jsonb_array_elements(_items) as elem(value) where (elem.value->>'product_id')::uuid=v_product_id) then raise exception 'A selected item is unavailable or has insufficient stock'; end if;
  v_total:=v_total+(v_product.price_kes+v_custom_fee)*v_qty;
 end loop;
 insert into public.shop_orders(customer_name,customer_email,customer_phone,fulfillment,delivery_details,amount_kes,reservation_expires_at)
 values(btrim(_customer_name),lower(btrim(_customer_email)),btrim(_customer_phone),_fulfillment,coalesce(_delivery_details,''),v_total,now()+interval '20 minutes') returning * into v_order;
 for v_item in select value from jsonb_array_elements(_items) loop
  v_qty:=(v_item->>'quantity')::integer; v_size:=nullif(btrim(v_item->>'size'),'');
  v_custom_name:=nullif(btrim(v_item->>'custom_name'),''); v_custom_number:=nullif(btrim(v_item->>'custom_number'),'');
  v_customize:=coalesce((v_item->>'customize')::boolean,false);
  select * into v_product from public.shop_products where id=(v_item->>'product_id')::uuid;
  v_custom_fee:=case when v_customize then v_product.customization_fee_kes else 0 end;
  insert into public.shop_order_items(order_id,product_id,product_name,unit_price_kes,quantity,line_total_kes,selected_size,selected_color,custom_name,custom_number,customization_fee_kes)
  values(v_order.id,v_product.id,v_product.name,v_product.price_kes,v_qty,(v_product.price_kes+v_custom_fee)*v_qty,v_size,null,
    case when v_customize then v_custom_name else null end,
    case when v_customize then v_custom_number else null end,v_custom_fee);
 end loop;
 return jsonb_build_object('order_id',v_order.id,'order_number',v_order.order_number,'amount_kes',v_order.amount_kes,'currency','KES','reservation_expires_at',v_order.reservation_expires_at);
end $function$
```

## 115. public.shop_expire_orders()
Owner postgres; PL/pgSQL; returns integer; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_expire_orders()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_count integer;
begin
 update public.shop_orders set status='expired'
 where status='pending_payment' and reservation_expires_at<=now();
 get diagnostics v_count=row_count;
 return v_count;
end $function$
```

## Notes
Function bodies expose dependencies on public.shop_kenya_public_holidays, public.shop_orders, public.shop_products, public.shop_order_items and private implementations. This is source-level dependency evidence; pg_depend may not record all PL/pgSQL references. The private.shop_checkout_rate_limit object remains unchanged; no production writes, grants, revokes or candidate migrations were executed.
