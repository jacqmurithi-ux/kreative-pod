# Production routine definitions — batch 025

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: deterministic ordinal page 116–120, ordered by schema, routine name, identity arguments and OID.
- Exactly five rows returned. Full definitions persisted.

## 116. public.shop_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare
 v_payment public.shop_payments%rowtype; v_order public.shop_orders%rowtype; v_item record; v_reserved integer;
begin
 select * into v_payment from public.shop_payments where reference=_reference for update;
 if not found then raise exception 'Unknown payment reference'; end if;
 if _currency<>'KES' or _amount_minor<>round(v_payment.amount_kes*100)::bigint then raise exception 'Payment amount or currency mismatch'; end if;
 select * into v_order from public.shop_orders where id=v_payment.order_id for update;
 if v_order.status in ('paid','fulfilled','payment_review') then return jsonb_build_object('status',v_order.status,'order_number',v_order.order_number,'already_finalized',true); end if;
 if not exists(select 1 from public.shop_order_items where order_id=v_order.id) then
  update public.shop_payments set status='success',provider_payload=_provider_payload,verified_at=now() where id=v_payment.id;
  update public.shop_orders set status='payment_review' where id=v_order.id;
  return jsonb_build_object('status','payment_review','order_number',v_order.order_number,'reason','Verified payment belongs to an order with no items; manual review required');
 end if;
 if v_order.status in ('payment_failed','cancelled') then
  update public.shop_payments set status='success',provider_payload=_provider_payload,verified_at=now() where id=v_payment.id;
  update public.shop_orders set status='payment_review' where id=v_order.id;
  return jsonb_build_object('status','payment_review','order_number',v_order.order_number,'reason','Successful payment arrived for a failed or cancelled order; manual review required');
 end if;
 for v_item in select product_id,sum(quantity)::integer as quantity from public.shop_order_items where order_id=v_order.id group by product_id order by product_id loop
  perform 1 from public.shop_products where id=v_item.product_id for update;
  select coalesce(sum(oi.quantity),0)::integer into v_reserved from public.shop_order_items oi join public.shop_orders o on o.id=oi.order_id where oi.product_id=v_item.product_id and o.status='pending_payment' and o.reservation_expires_at>now() and o.id<>v_order.id;
  if v_order.reservation_expires_at<=now() or v_order.status<>'pending_payment' then
   if (select stock_quantity from public.shop_products where id=v_item.product_id)-v_reserved<v_item.quantity then
    update public.shop_payments set status='success',provider_payload=_provider_payload,verified_at=now() where id=v_payment.id;
    update public.shop_orders set status='payment_review' where id=v_order.id;
    return jsonb_build_object('status','payment_review','order_number',v_order.order_number,'reason','Payment received after reservation expiry; stock requires manual review');
   end if;
  end if;
 end loop;
 update public.shop_orders set status='paid',paid_at=now() where id=v_order.id;
 perform set_config('app.shop_stock_order_id',v_order.id::text,true);
 perform set_config('app.shop_stock_reason','Stock deducted after verified Paystack payment',true);
 for v_item in select product_id,sum(quantity)::integer as quantity from public.shop_order_items where order_id=v_order.id group by product_id loop
  update public.shop_products set stock_quantity=stock_quantity-v_item.quantity,updated_at=now() where id=v_item.product_id and stock_quantity>=v_item.quantity;
  if not found then raise exception 'Stock changed during payment finalization'; end if;
 end loop;
 perform set_config('app.shop_stock_order_id','',true); perform set_config('app.shop_stock_reason','',true);
 update public.shop_payments set status='success',provider_payload=_provider_payload,verified_at=now() where id=v_payment.id;
 return jsonb_build_object('status','paid','order_number',v_order.order_number,'already_finalized',false);
end $function$
```

## 117. public.shop_manager_access()
Owner postgres; SQL; returns boolean; STABLE; not SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_manager_access()
 RETURNS boolean LANGUAGE sql STABLE SET search_path TO ''
AS $function$ select private.shop_can_manage() $function$
```

## 118. public.shop_mark_fulfilled(_order_id uuid)
Owner postgres; SQL; returns boolean; VOLATILE; not SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_mark_fulfilled(_order_id uuid)
 RETURNS boolean LANGUAGE sql SET search_path TO ''
AS $function$
  select private.shop_mark_fulfilled_impl(_order_id);
$function$
```

## 119. public.shop_update_fulfillment(_order_id uuid, _new_status text, _note text)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.shop_update_fulfillment(_order_id uuid, _new_status text, _note text DEFAULT ''::text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare
  v_order public.shop_orders%rowtype;
  v_allowed boolean := false;
begin
  if not private.shop_can_manage() then raise exception 'Only active Admin and Chairman roles can update fulfilment'; end if;
  if _new_status not in ('processing','ready_for_pickup','dispatched','completed') then raise exception 'Invalid fulfilment status'; end if;
  if length(coalesce(_note,'')) > 500 then raise exception 'Fulfilment note is too long'; end if;
  select * into v_order from public.shop_orders where id=_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.status not in ('paid','fulfilled') then raise exception 'Only payment-confirmed orders can be processed'; end if;
  if v_order.fulfillment_status='awaiting_processing' and _new_status='processing' then v_allowed:=true; end if;
  if v_order.fulfillment_status='processing' and _new_status in ('ready_for_pickup','dispatched') then
    if (v_order.fulfillment='pickup' and _new_status='ready_for_pickup') or (v_order.fulfillment='delivery' and _new_status='dispatched') then v_allowed:=true; end if;
  end if;
  if v_order.fulfillment_status in ('ready_for_pickup','dispatched') and _new_status='completed' then v_allowed:=true; end if;
  if not v_allowed then raise exception 'That fulfilment transition is not allowed for this order'; end if;
  update public.shop_orders set
    fulfillment_status=_new_status,
    fulfillment_updated_at=now(),
    completed_at=case when _new_status='completed' then now() else completed_at end,
    status=case when _new_status='completed' then 'fulfilled' else status end
  where id=_order_id;
  insert into public.shop_fulfillment_events(order_id,previous_status,new_status,note,actor_id)
  values(_order_id,v_order.fulfillment_status,_new_status,btrim(coalesce(_note,'')),auth.uid());
  return jsonb_build_object('order_id',_order_id,'fulfillment_status',_new_status);
end $function$
```

## 120. public.social_monthly_summary()
Owner postgres; SQL; returns TABLE(month date, platform text, posts_published bigint, sponsor_tagged_posts bigint, total_views bigint, average_views bigint, likes bigint, comments bigint, shares bigint, engagement_rate numeric, followers_gained bigint); STABLE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.social_monthly_summary()
 RETURNS TABLE(month date, platform text, posts_published bigint, sponsor_tagged_posts bigint, total_views bigint, average_views bigint, likes bigint, comments bigint, shares bigint, engagement_rate numeric, followers_gained bigint)
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
  with post_month as (
    select date_trunc('month', coalesce(p.posted_at, p.planned_for))::date as month,
           p.channel as platform,
           count(*)::bigint as posts_published,
           count(*) filter (where p.sponsor_id is not null)::bigint as sponsor_tagged_posts,
           coalesce(sum(s.views), 0)::bigint as total_views,
           coalesce(round(avg(s.views)), 0)::bigint as average_views,
           coalesce(sum(s.likes), 0)::bigint as likes,
           coalesce(sum(s.comments), 0)::bigint as comments,
           coalesce(sum(s.shares), 0)::bigint as shares,
           case when coalesce(sum(s.views), 0) = 0 then 0::numeric
                else round(sum(s.likes + s.comments + s.shares)::numeric / sum(s.views)::numeric, 4)
           end as engagement_rate
    from public.social_posts p
    left join public.social_post_stats s on s.post_id = p.id
    where p.status = 'posted'
      and coalesce(p.posted_at, p.planned_for) is not null
    group by 1, 2
  ), follower_month as (
    select f.month, f.platform, sum(f.new_followers)::bigint as followers_gained
    from public.social_followers f
    group by f.month, f.platform
  )
  select coalesce(pm.month, fm.month),
         coalesce(pm.platform, fm.platform),
         coalesce(pm.posts_published, 0)::bigint,
         coalesce(pm.sponsor_tagged_posts, 0)::bigint,
         coalesce(pm.total_views, 0)::bigint,
         coalesce(pm.average_views, 0)::bigint,
         coalesce(pm.likes, 0)::bigint,
         coalesce(pm.comments, 0)::bigint,
         coalesce(pm.shares, 0)::bigint,
         coalesce(pm.engagement_rate, 0)::numeric,
         coalesce(fm.followers_gained, 0)::bigint
  from post_month pm
  full join follower_month fm using (month, platform)
  where auth.uid() is not null
    and (
      private.current_club_roles() && array[
        'media_team','chairman','secretary','treasurer','sponsor_lead','team_manager','coach','sponsor'
      ]::text[]
      or private.is_active_platform_admin((select auth.uid()))
    );
$function$
```

## Notes
These routines include the existing shop order, Paystack payment finalization and fulfilment lifecycle. Their bodies reference public.shop_payments, shop_orders, shop_order_items, shop_products, shop_fulfillment_events, shop_kenya_public_holidays, social_posts, social_post_stats, social_followers and private helper routines. No routine was executed; extraction was read-only.
