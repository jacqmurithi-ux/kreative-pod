# Production routine definitions — batch 007

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 30.
- Method: pg_get_functiondef with owner, language, kind, security, volatility, strictness, parallel, config and raw ACL metadata.
- Page size 5; previously counted total 166.

## 1. private.role_can_manage_record(_roles text[], _type text)

- Owner postgres; SQL function; returns boolean; IMMUTABLE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.role_can_manage_record(_roles text[], _type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
 select coalesce('chairman'=any(_roles) or
 (not ('team_manager'=any(_roles)) and ('secretary'=any(_roles) or (_type='news' and 'media_team'=any(_roles)) or (_type='sponsor' and 'sponsor_lead'=any(_roles)))) or
 (_type in('player','fixture','activity') and _roles && array['team_manager','coach']::text[]),false)
$function$
```

## 2. private.secretary_actor_can_manage()

- Owner postgres; SQL function; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.secretary_actor_can_manage()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select auth.uid() is not null and (
   private.is_active_platform_admin(auth.uid()) or
   'chairman' = any(private.current_club_roles()) or
   'secretary' = any(private.current_club_roles())
 )
$function$
```

## 3. private.secretary_edit_distance(a text, b text)

- Owner postgres; PL/pgSQL function; returns integer; IMMUTABLE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.secretary_edit_distance(a text, b text)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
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

## 4. private.shop_adjust_stock_impl(_product_id uuid, _quantity_change integer, _reason text)

- Owner postgres; PL/pgSQL function; returns integer; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_adjust_stock_impl(_product_id uuid, _quantity_change integer, _reason text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_stock integer;
begin
  if not private.shop_can_manage() then raise exception 'Not authorised'; end if;
  if _quantity_change = 0 or abs(_quantity_change) > 10000 then
    raise exception 'Enter a stock change between -10000 and 10000, excluding zero';
  end if;
  if length(btrim(coalesce(_reason,''))) not between 2 and 500 then
    raise exception 'A reason is required for every stock movement';
  end if;
  perform set_config('app.shop_stock_reason',btrim(_reason),true);
  perform set_config('app.shop_stock_order_id','',true);
  update public.shop_products
    set stock_quantity=stock_quantity+_quantity_change
    where id=_product_id and stock_quantity+_quantity_change>=0
    returning stock_quantity into v_stock;
  if not found then raise exception 'Product not found or stock cannot become negative'; end if;
  return v_stock;
end $function$
```

## 5. private.shop_can_manage()

- Owner postgres; SQL function; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_can_manage()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select coalesce(private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()),false) $function$
```

## Notes

- This batch crosses club authorization, secretary tooling, marketplace/shop security.
- Preserve the catalog-returned routine order and raw ACLs. Effective privilege analysis remains separate.
- No production writes, grants, revokes or candidate migrations were executed.
