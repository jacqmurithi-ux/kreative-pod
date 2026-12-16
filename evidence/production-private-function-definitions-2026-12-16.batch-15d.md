# Production private function source — batch 15D (offset 32)

PostgreSQL 17.11, captured 2026-12-16. Eight rows returned in name/OID order. Read-only.
Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 32;
```

All owner postgres; non-leakproof, non-strict, parallel unsafe; search_path empty.

## Exact returned definitions

### OID 18322 — private.secretary_edit_distance(a text,b text)
SECURITY INVOKER; IMMUTABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.secretary_edit_distance(a text, b text)
 RETURNS integer LANGUAGE plpgsql IMMUTABLE SET search_path TO ''
AS $function$
declare i integer; j integer; ca integer; cb integer; prev integer[]; curr integer[]; cost integer; n integer; m integer;
begin
 a:=lower(regexp_replace(coalesce(a,''),'[^a-z0-9]','','g'));
 b:=lower(regexp_replace(coalesce(b,''),'[^a-z0-9]','','g'));
 n:=length(a); m:=length(b);
 if n=0 then return m; end if; if m=0 then return n; end if;
 prev:=array(select generate_series(0,m));
 for i in 1..n loop
  curr:=array_fill(0,array[m+1]); curr[1]:=i;
  for j in 1..m loop
   cost:=case when substr(a,i,1)=substr(b,j,1) then 0 else 1 end;
   curr[j+1]:=least(curr[j]+1,prev[j+1]+1,prev[j]+cost);
  end loop;
  prev:=curr;
 end loop;
 return prev[m+1];
end $function$
```

### OID 21855 — private.shop_adjust_stock_impl(uuid,integer,text)
SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.shop_adjust_stock_impl(_product_id uuid, _quantity_change integer, _reason text)
 RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_stock integer;
begin
 if not private.shop_can_manage() then raise exception 'Not authorised'; end if;
 if _quantity_change = 0 or abs(_quantity_change) > 10000 then raise exception 'Enter a stock change between -10000 and 10000, excluding zero'; end if;
 if length(btrim(coalesce(_reason,''))) not between 2 and 500 then raise exception 'A reason is required for every stock movement'; end if;
 perform set_config('app.shop_stock_reason',btrim(_reason),true);
 perform set_config('app.shop_stock_order_id','',true);
 update public.shop_products set stock_quantity=stock_quantity+_quantity_change
 where id=_product_id and stock_quantity+_quantity_change>=0 returning stock_quantity into v_stock;
 if not found then raise exception 'Product not found or stock cannot become negative'; end if;
 return v_stock;
end $function$
```

### OID 21760 — private.shop_can_manage()
SECURITY DEFINER; STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.shop_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ select coalesce(private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()),false) $function$
```

### OID 21777 — private.shop_checkout_rate_limit(text)
SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres,service_role=X/postgres}`.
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

### OID 21961 — private.shop_fulfillment_events_immutable()
SECURITY INVOKER; VOLATILE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.shop_fulfillment_events_immutable()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$ begin raise exception 'Fulfilment history is immutable'; end $function$
```

### OID 21778 — private.shop_guard_reserved_stock()
SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.shop_guard_reserved_stock()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_reserved integer;
begin
 select coalesce(sum(oi.quantity),0)::integer into v_reserved
 from public.shop_order_items oi join public.shop_orders o on o.id=oi.order_id
 where oi.product_id=new.id and o.status='pending_payment' and o.reservation_expires_at>now();
 if new.stock_quantity<v_reserved then raise exception 'Stock cannot be reduced below the quantity reserved by pending checkouts'; end if;
 return new;
end $function$
```

### OID 21847 — private.shop_log_stock_movement()
SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.shop_log_stock_movement()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_reason text; v_order_id uuid; v_type text;
begin
 if tg_op = 'INSERT' then
  if new.stock_quantity > 0 then
   insert into public.shop_stock_movements(product_id,movement_type,quantity_change,quantity_before,quantity_after,reason,actor_id)
   values(new.id,'opening_stock',new.stock_quantity,0,new.stock_quantity,'Opening stock recorded when product was created',auth.uid());
  end if;
  return new;
 end if;
 if new.stock_quantity is distinct from old.stock_quantity then
  v_reason := nullif(current_setting('app.shop_stock_reason',true),'');
  v_order_id := nullif(current_setting('app.shop_stock_order_id',true),'')::uuid;
  if v_order_id is not null then v_type := 'sale'; v_reason := coalesce(v_reason,'Stock deducted after verified payment');
  else v_type := 'adjustment'; v_reason := coalesce(v_reason,'Stock quantity updated'); end if;
  insert into public.shop_stock_movements(product_id,movement_type,quantity_change,quantity_before,quantity_after,reason,order_id,actor_id)
  values(new.id,v_type,new.stock_quantity-old.stock_quantity,old.stock_quantity,new.stock_quantity,v_reason,v_order_id,auth.uid());
 end if;
 return new;
end $function$
```

### OID 21856 — private.shop_mark_fulfilled_impl(uuid)
SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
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

## Integrity and limits
Eight rows returned. Definitions transcribed from live `pg_get_functiondef` output; query results are retained in session, this file is a curated textual capture. Continue offset 40. Complete private routine count/pagination, full effective EXECUTE matrix, dependencies, client-side dump and SHA-256 remain outstanding.
No production writes, grants/revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
