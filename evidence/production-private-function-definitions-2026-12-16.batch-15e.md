# Production private function source — batch 15E (offset 40)

PostgreSQL 17.11 catalogue query, captured 2026-12-16. Exactly eight rows returned. Read-only.
Query ordered by function name/OID, LIMIT 8 OFFSET 40. Definitions below preserve the returned bodies.

## Records

**OID 21973 — private.shop_set_estimated_fulfillment_dates()**; owner postgres; INVOKER; VOLATILE; ACL `{postgres=X/postgres}`; search_path empty.
```sql
CREATE OR REPLACE FUNCTION private.shop_set_estimated_fulfillment_dates()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
declare v_custom boolean := false; v_paid_date date;
begin
  if new.status='paid' and (tg_op='INSERT' or old.status is distinct from 'paid') then
    v_paid_date := (coalesce(new.paid_at,now()) at time zone 'Africa/Nairobi')::date;
    select exists(select 1 from public.shop_order_items i join public.shop_products p on p.id=i.product_id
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

**OID 21685 — private.shop_set_product_audit_fields()**; INVOKER; VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.shop_set_product_audit_fields()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin
 if tg_op='INSERT' then new.created_by := auth.uid();
 elsif new.created_by is distinct from old.created_by then raise exception 'created_by is immutable after product creation';
 end if;
 new.updated_by := auth.uid(); new.updated_at := clock_timestamp(); return new;
end $function$
```

**OID 21845 — private.shop_stock_movements_immutable()**; INVOKER; VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.shop_stock_movements_immutable()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin raise exception 'Stock movement history is immutable'; end $function$
```

**OID 19556 — private.sponsor_can_read_agreement_path(_name text)**; DEFINER; STABLE; ACL postgres, authenticated.
```sql
CREATE OR REPLACE FUNCTION private.sponsor_can_read_agreement_path(_name text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and 'sponsor'=any(private.current_club_roles()) and exists(
 select 1 from private.sponsor_user_links l join private.sponsor_agreements a on a.sponsor_record_id=l.sponsor_record_id
 join private.club_records c on c.id=l.sponsor_record_id and c.record_type='sponsor' and c.publication_status='approved'
 join private.account_access aa on aa.user_id=l.user_id and aa.status='approved'
 join auth.users u on u.id=l.user_id and u.email_confirmed_at is not null
 where l.user_id=auth.uid() and l.active and a.signed_document_path=_name)
$function$
```

**OID 19557 — private.sponsor_can_read_tagged_media_path(_name text)**; DEFINER; STABLE; ACL postgres, authenticated.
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

**OID 19035 — private.sponsor_eval_can_manage()**; DEFINER; STABLE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sponsor_eval_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and (private.is_active_platform_admin(auth.uid()) or
 'chairman'=any(private.current_club_roles()) or 'sponsor_lead'=any(private.current_club_roles()))
$function$
```

**OID 19078 — private.sponsor_proposal_immutable_guard()**; DEFINER; VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sponsor_proposal_immutable_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.status = 'accepted' then raise exception 'Accepted proposals are immutable'; end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and old.status = 'accepted' then
    if old.agreement_id is null and new.agreement_id is not null
       and (to_jsonb(new) - 'agreement_id') = (to_jsonb(old) - 'agreement_id') then return new; end if;
    if to_jsonb(new) is distinct from to_jsonb(old) then
      raise exception 'Accepted proposals are immutable except for initial agreement linking';
    end if;
  end if;
  return new;
end
$function$
```

**OID 19080 — private.sponsor_proposal_version_guard()**; DEFINER; VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sponsor_proposal_version_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare proposal_id_to_check uuid; proposal_status text;
begin
  if tg_op = 'DELETE' then proposal_id_to_check := old.proposal_id;
  else proposal_id_to_check := new.proposal_id; end if;
  if tg_op = 'UPDATE' and old.proposal_id is distinct from new.proposal_id then
    raise exception 'Proposal version cannot be moved to another proposal';
  end if;
  select p.status into proposal_status from private.sponsor_proposals p
  where p.id = proposal_id_to_check for update;
  if proposal_status is null then raise exception 'Proposal not found for version'; end if;
  if proposal_status = 'accepted' then raise exception 'Versions of accepted proposals are immutable'; end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end
$function$
```

All eight owners postgres, non-leakproof, non-strict, parallel unsafe; all set empty search_path. Exact raw ACLs noted per row above.

Eight rows returned at offset 40. This does not prove private pagination completion; count and final-page check still required. No writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
