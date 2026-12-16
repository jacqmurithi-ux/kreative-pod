# Production public function definitions — batch P06 (offset 48)

Read-only PostgreSQL catalogue extraction, 2026-12-16. Ordered by proname/OID; eight records. Owner postgres for all. proleakproof=false, proisstrict=false, proparallel='u', proconfig={search_path=""}.

Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 48;
```

## Metadata

| OID | Routine | Identity arguments | Security | Volatility | Raw proacl |
|---:|---|---|---|---|---|
| 18329 | secretary_log_duplicate_decision | _record_id uuid, _match_id uuid, _resolution text, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18324 | secretary_merge_player_records | _keep_id uuid, _duplicate_id uuid, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18320 | secretary_save_record | _id uuid, _section_key text, _data jsonb, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18321 | secretary_set_status | _id uuid, _status text, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21972 | shop_add_business_days | _start date, _days integer | DEFINER | stable | {postgres=X/postgres,service_role=X/postgres} |
| 21849 | shop_adjust_stock | _product_id uuid, _quantity_change integer, _reason text | INVOKER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21859 | shop_checkout_rate_limit | _ip_hash text | INVOKER | volatile | {postgres=X/postgres,service_role=X/postgres} |
| 21781 | shop_create_order | _items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text | DEFINER | volatile | {postgres=X/postgres,service_role=X/postgres} |

## Exact definitions

### OID 18329 — public.secretary_log_duplicate_decision
```sql
CREATE OR REPLACE FUNCTION public.secretary_log_duplicate_decision(_record_id uuid, _match_id uuid, _resolution text, _reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; p private.club_records%rowtype; m private.club_records%rowtype;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not (adm or 'chairman'=any(r) or 'secretary'=any(r) or 'team_manager'=any(r)) then raise exception 'Player register access required'; end if;
 if _resolution not in ('not_duplicate') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Resolution and reason required'; end if;
 select * into p from private.club_records where id=_record_id and record_type='player';
 if not found then raise exception 'Player record not found'; end if;
 if _match_id is not null then
  select * into m from private.club_records where id=_match_id and record_type='player';
  if not found then raise exception 'Matching player record not found'; end if;
 end if;
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(_record_id,'membership',auth.uid(),'player_duplicate_marked_not_duplicate',
  jsonb_build_object('name',p.data->>'name','matched_record_id',_match_id),
  jsonb_build_object('resolution',_resolution,'match_name',m.data->>'name'),p.publication_status,p.publication_status,adm or 'chairman'=any(r),btrim(_reason));
 return true;
end $function$
```

### OID 18324 — public.secretary_merge_player_records
```sql
CREATE OR REPLACE FUNCTION public.secretary_merge_player_records(_keep_id uuid, _duplicate_id uuid, _reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; keep private.club_records%rowtype; dup private.club_records%rowtype; merged jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not (adm or 'chairman'=any(r) or 'secretary'=any(r) or 'team_manager'=any(r)) then raise exception 'Secretary or authorized player-register manager required'; end if;
 if _keep_id=_duplicate_id or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Choose two different records and provide a reason'; end if;
 select * into keep from private.club_records where id=_keep_id and record_type='player' for update;
 select * into dup from private.club_records where id=_duplicate_id and record_type='player' for update;
 if keep.id is null or dup.id is null then raise exception 'Both player records must exist'; end if;
 merged:=dup.data||keep.data;
 update private.club_records set data=merged,publication_status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=keep.id;
 update private.club_records set publication_status='archived',updated_by=auth.uid(),updated_at=now() where id=dup.id;
 insert into private.club_record_audit(actor_user_id,record_id,record_type,action_key,reason)
 values(auth.uid(),keep.id,'player','duplicate_merge_kept',btrim(_reason)),(auth.uid(),dup.id,'player','duplicate_merge_archived_into_'||keep.id::text,btrim(_reason));
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(keep.id,'membership',auth.uid(),'player_duplicate_merge',jsonb_build_object('data',keep.data),jsonb_build_object('data',merged,'duplicate_id',dup.id),keep.publication_status,'draft',adm or 'chairman'=any(r),btrim(_reason));
 return true;
end $function$
```

### OID 18320 — public.secretary_save_record
```sql
CREATE OR REPLACE FUNCTION public.secretary_save_record(_id uuid, _section_key text, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare adm boolean; sec boolean; old private.secretary_records%rowtype; rid uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); sec:='secretary'=any(private.current_club_roles());
 if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then raise exception 'Secretary or admin required' using errcode='42501'; end if;
 if _section_key not in ('meeting','correspondence','registration','membership','document','notice','election','report') then raise exception 'Unsupported Secretary record type'; end if;
 if jsonb_typeof(coalesce(_data,'{}'::jsonb))<>'object' then raise exception 'Record data must be an object'; end if;
 if length(btrim(coalesce(_data->>'title',_data->>'name',_data->>'subject',''))) < 2 then raise exception 'A title, name or subject is required'; end if;
 if _id is null then
  insert into private.secretary_records(section_key,data,publication_status,created_by,updated_by)
  values(_section_key,_data,'draft',auth.uid(),auth.uid()) returning id into rid;
  insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,new_data,new_status,is_admin_override)
  values(rid,_section_key,auth.uid(),'record_created',_data,'draft',adm or 'chairman'=any(private.current_club_roles()));
 else
  select * into old from private.secretary_records where id=_id for update;
  if not found then raise exception 'Secretary record not found'; end if;
  if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then
   raise exception 'Only the Secretary who created this record or an admin may edit it' using errcode='42501';
  end if;
  if old.publication_status='approved' and not (adm or 'chairman'=any(private.current_club_roles())) then
   raise exception 'Approved records require admin override; create a correction draft instead' using errcode='42501';
  end if;
  if (adm or 'chairman'=any(private.current_club_roles())) and length(btrim(coalesce(_reason,'')))<3 then
   raise exception 'A reason of at least 3 characters is required for admin overrides' using errcode='22023';
  end if;
  update private.secretary_records set section_key=_section_key,data=_data,publication_status='draft',
    approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=_id;
  rid:=_id;
  insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
  values(rid,_section_key,auth.uid(),'record_updated',old.data,_data,old.publication_status,'draft',adm or 'chairman'=any(private.current_club_roles()),
    case when adm or 'chairman'=any(private.current_club_roles()) then btrim(_reason) else null end);
 end if;
 return rid;
end $function$
```

### OID 18321 — public.secretary_set_status
```sql
CREATE OR REPLACE FUNCTION public.secretary_set_status(_id uuid, _status text, _reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare adm boolean; sec boolean; old private.secretary_records%rowtype;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); sec:='secretary'=any(private.current_club_roles());
 if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then raise exception 'Secretary or admin required' using errcode='42501'; end if;
 if _status not in ('approved','draft','archived') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Valid status and reason required'; end if;
 select * into old from private.secretary_records where id=_id for update;
 if not found then raise exception 'Secretary record not found'; end if;
 if not (adm or 'chairman'=any(private.current_club_roles()) or (sec and old.created_by=auth.uid())) then raise exception 'Not permitted to review this record' using errcode='42501'; end if;
 if _status='approved' and not (adm or 'chairman'=any(private.current_club_roles())) then
  raise exception 'Secretary records must be approved by Chairman or admin' using errcode='42501';
 end if;
 update private.secretary_records set publication_status=_status,
  approved_by=case when _status='approved' then auth.uid() else null end,
  approved_at=case when _status='approved' then now() else null end,
  updated_by=auth.uid(),updated_at=now() where id=_id;
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(old.id,old.section_key,auth.uid(),'publication_'||_status,old.data,old.data,old.publication_status,_status,adm or 'chairman'=any(private.current_club_roles()),btrim(_reason));
 return true;
end $function$
```

### OID 21972 — public.shop_add_business_days
```sql
CREATE OR REPLACE FUNCTION public.shop_add_business_days(_start date, _days integer)
 RETURNS date LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_date date := _start; v_count integer := 0;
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

### OID 21849 — public.shop_adjust_stock
```sql
CREATE OR REPLACE FUNCTION public.shop_adjust_stock(_product_id uuid, _quantity_change integer, _reason text)
 RETURNS integer LANGUAGE sql SET search_path TO ''
AS $function$
 select private.shop_adjust_stock_impl(_product_id,_quantity_change,_reason);
$function$
```

### OID 21859 — public.shop_checkout_rate_limit
```sql
CREATE OR REPLACE FUNCTION public.shop_checkout_rate_limit(_ip_hash text)
 RETURNS boolean LANGUAGE sql SET search_path TO ''
AS $function$
 select private.shop_checkout_rate_limit(_ip_hash);
$function$
```

### OID 21781 — public.shop_create_order
```sql
CREATE OR REPLACE FUNCTION public.shop_create_order(_items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text DEFAULT ''::text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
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

## Capture limitations
Eight catalogue records were returned at offset 48. This is a readable persisted transcription of connector-returned definitions, not a byte-preserving dump. Confirm exact definition bytes, count and metadata against the authorized client-side PostgreSQL 17.11 schema-only export. Continue at offset 56.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
