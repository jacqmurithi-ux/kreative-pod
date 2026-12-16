# Production routine definitions — batch 009

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 40.
- Page size 5; previous catalog count 166.

## 1. private.shop_set_estimated_fulfillment_dates()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_set_estimated_fulfillment_dates()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
declare v_custom boolean := false; v_paid_date date;
begin
  if new.status='paid' and (tg_op='INSERT' or old.status is distinct from 'paid') then
    v_paid_date := (coalesce(new.paid_at,now()) at time zone 'Africa/Nairobi')::date;
    select exists(select 1 from public.shop_order_items i
      join public.shop_products p on p.id=i.product_id
      where i.order_id=new.id and coalesce(p.customization_enabled,false)=true) into v_custom;
    if new.fulfillment='pickup' then
      new.estimated_ready_date := public.shop_add_business_days(v_paid_date,case when v_custom then 5 else 1 end);
      new.estimated_dispatch_date := null; new.estimated_delivery_from := null; new.estimated_delivery_to := null;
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

## 2. private.shop_set_product_audit_fields()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_set_product_audit_fields()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin
 if tg_op='INSERT' then new.created_by := auth.uid();
 elsif new.created_by is distinct from old.created_by then raise exception 'created_by is immutable after product creation';
 end if;
 new.updated_by := auth.uid(); new.updated_at := clock_timestamp();
 return new;
end $function$
```

## 3. private.shop_stock_movements_immutable()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.shop_stock_movements_immutable()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin raise exception 'Stock movement history is immutable'; end $function$
```

## 4. private.sponsor_can_read_agreement_path(_name text)

- Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_can_read_agreement_path(_name text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and 'sponsor'=any(private.current_club_roles()) and exists(
 select 1 from private.sponsor_user_links l
 join private.sponsor_agreements a on a.sponsor_record_id=l.sponsor_record_id
 join private.club_records c on c.id=l.sponsor_record_id and c.record_type='sponsor' and c.publication_status='approved'
 join private.account_access aa on aa.user_id=l.user_id and aa.status='approved'
 join auth.users u on u.id=l.user_id and u.email_confirmed_at is not null
 where l.user_id=auth.uid() and l.active and a.signed_document_path=_name)
$function$
```

## 5. private.sponsor_can_read_tagged_media_path(_name text)

- Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_can_read_tagged_media_path(_name text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and 'sponsor'=any(private.current_club_roles()) and exists(
 select 1 from private.sponsor_user_links l
 join private.sponsor_media_shares sh on sh.sponsor_record_id=l.sponsor_record_id and sh.media_table='fan_gallery'
 join public.fan_gallery g on g.id=sh.media_record_id and g.image_path=_name and g.status='approved'
 join private.club_records c on c.id=l.sponsor_record_id and c.record_type='sponsor' and c.publication_status='approved'
 join private.account_access aa on aa.user_id=l.user_id and aa.status='approved'
 join auth.users u on u.id=l.user_id and u.email_confirmed_at is not null
 where l.user_id=auth.uid() and l.active)
$function$
```

## Notes

- Routine source bodies retained; dependencies referenced inside PL/pgSQL/SQL bodies require source review beyond pg_depend.
- Raw ACLs preserved. Effective privileges and default ACLs remain to be reconciled.
- No production writes, grants, revokes or candidate migrations were executed.
