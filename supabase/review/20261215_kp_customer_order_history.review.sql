-- KREATIVE POD customer-safe order history and verified legacy identity linking.
-- REVIEW ONLY. Apply after the foundation, onboarding, operations kernel and
-- typed legacy materializer. Does not expose raw customer, payment or address data.

begin;

create table if not exists private.kp_customer_identity_link_events (
  order_id uuid primary key references public.kp_orders(id) on delete restrict,
  customer_user_id uuid not null references auth.users(id) on delete restrict,
  verified_email_sha256 text not null check (verified_email_sha256 ~ '^[0-9a-f]{64} public.kp_get_customer_order_history(
  p_limit integer default 50
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_email text;
  v_email_confirmed_at timestamptz;
  v_linked integer := 0;
  v_orders jsonb := '[]'::jsonb;
begin
  if v_actor is null then
    raise exception 'authenticated customer session required' using errcode = '42501';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'history limit must be between 1 and 100' using errcode = '22023';
  end if;

  select lower(btrim(u.email)), u.email_confirmed_at
    into v_email, v_email_confirmed_at
  from auth.users u
  where u.id = v_actor;

  if v_email is null or v_email_confirmed_at is null then
    raise exception 'verified email address required for customer order history'
      using errcode = '42501';
  end if;

  -- Link only unclaimed legacy orders whose archived customer email exactly
  -- matches the caller's verified Auth email. Never match by name or phone.
  with linked_orders as (
    update public.kp_orders o
    set customer_user_id = v_actor
    from private.kp_legacy_order_private_details d
    where d.order_id = o.id
      and o.customer_user_id is null
      and lower(btrim(d.customer_email)) = v_email
    returning o.id
  )
  insert into private.kp_customer_identity_link_events(
    order_id,customer_user_id,verified_email_sha256,match_method
  )
  select id,v_actor,
    encode(extensions.digest(convert_to(v_email,'UTF8'),'sha256'),'hex'),
    'exact_verified_email'
  from linked_orders;
  get diagnostics v_linked = row_count;

  select coalesce(jsonb_agg(x.order_record order by x.created_at desc), '[]'::jsonb)
    into v_orders
  from (
    select o.created_at,
      jsonb_build_object(
        'order_id', o.id,
        'order_number', o.order_number,
        'currency', o.currency,
        'total_kes', o.total_kes,
        'payment_state', o.payment_state,
        'created_at', o.created_at,
        'legacy_import', exists (
          select 1 from public.kp_source_record_map sm
          where sm.target_entity = 'kp_orders'
            and sm.target_record_id = o.id
            and sm.source_system = 'timau_union_fc_shop'
        ),
        'creator_orders', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'creator_order_id', co.id,
              'creator_name', c.display_name,
              'creator_slug', c.slug,
              'status', co.status,
              'created_at', co.created_at,
              'items', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'title', oi.product_title_snapshot,
                    'quantity', oi.quantity,
                    'unit_price_kes', oi.unit_price_kes,
                    'line_total_kes', oi.unit_price_kes * oi.quantity
                  ) order by oi.created_at, oi.id
                )
                from public.kp_order_items oi
                where oi.creator_order_id = co.id
              ), '[]'::jsonb),
              'timeline', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'event', fe.event_type,
                    'occurred_at', fe.occurred_at
                  ) order by fe.occurred_at, fe.id
                )
                from public.kp_fulfilment_events fe
                where fe.creator_order_id = co.id
              ), '[]'::jsonb)
            ) order by c.display_name, co.created_at
          )
          from public.kp_creator_orders co
          join public.kp_creators c on c.id = co.creator_id
          where co.order_id = o.id
        ), '[]'::jsonb)
      ) as order_record
    from public.kp_orders o
    where o.customer_user_id = v_actor
    order by o.created_at desc, o.id
    limit p_limit
  ) x;

  return jsonb_build_object(
    'legacy_orders_linked', v_linked,
    'orders', v_orders
  );
end;
$$;

revoke all on function public.kp_get_customer_order_history(integer)
  from public, anon, service_role;
grant execute on function public.kp_get_customer_order_history(integer)
  to authenticated;

comment on function public.kp_get_customer_order_history(integer) is
  'Returns a bounded customer-safe order history. Links legacy orders only by exact match to the authenticated user''s verified email; excludes contact, delivery-address, payment-provider and internal evidence fields.';

commit;
),
  match_method text not null check (match_method = 'exact_verified_email'),
  linked_at timestamptz not null default clock_timestamp()
);
revoke all on private.kp_customer_identity_link_events from public, anon, authenticated;
grant select, insert on private.kp_customer_identity_link_events to service_role;
drop trigger if exists kp_customer_identity_link_events_immutable
  on private.kp_customer_identity_link_events;
create trigger kp_customer_identity_link_events_immutable
before update or delete on private.kp_customer_identity_link_events
for each row execute function private.kp_stage1_reject_mutation();

create or replace function public.kp_get_customer_order_history(
  p_limit integer default 50
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_email text;
  v_email_confirmed_at timestamptz;
  v_linked integer := 0;
  v_orders jsonb := '[]'::jsonb;
begin
  if v_actor is null then
    raise exception 'authenticated customer session required' using errcode = '42501';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'history limit must be between 1 and 100' using errcode = '22023';
  end if;

  select lower(btrim(u.email)), u.email_confirmed_at
    into v_email, v_email_confirmed_at
  from auth.users u
  where u.id = v_actor;

  if v_email is null or v_email_confirmed_at is null then
    raise exception 'verified email address required for customer order history'
      using errcode = '42501';
  end if;

  -- Link only unclaimed legacy orders whose archived customer email exactly
  -- matches the caller's verified Auth email. Never match by name or phone.
  update public.kp_orders o
  set customer_user_id = v_actor
  from private.kp_legacy_order_private_details d
  where d.order_id = o.id
    and o.customer_user_id is null
    and lower(btrim(d.customer_email)) = v_email;
  get diagnostics v_linked = row_count;

  select coalesce(jsonb_agg(x.order_record order by x.created_at desc), '[]'::jsonb)
    into v_orders
  from (
    select o.created_at,
      jsonb_build_object(
        'order_id', o.id,
        'order_number', o.order_number,
        'currency', o.currency,
        'total_kes', o.total_kes,
        'payment_state', o.payment_state,
        'created_at', o.created_at,
        'legacy_import', exists (
          select 1 from public.kp_source_record_map sm
          where sm.target_entity = 'kp_orders'
            and sm.target_record_id = o.id
            and sm.source_system = 'timau_union_fc_shop'
        ),
        'creator_orders', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'creator_order_id', co.id,
              'creator_name', c.display_name,
              'creator_slug', c.slug,
              'status', co.status,
              'created_at', co.created_at,
              'items', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'title', oi.product_title_snapshot,
                    'quantity', oi.quantity,
                    'unit_price_kes', oi.unit_price_kes,
                    'line_total_kes', oi.unit_price_kes * oi.quantity
                  ) order by oi.created_at, oi.id
                )
                from public.kp_order_items oi
                where oi.creator_order_id = co.id
              ), '[]'::jsonb),
              'timeline', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'event', fe.event_type,
                    'occurred_at', fe.occurred_at
                  ) order by fe.occurred_at, fe.id
                )
                from public.kp_fulfilment_events fe
                where fe.creator_order_id = co.id
              ), '[]'::jsonb)
            ) order by c.display_name, co.created_at
          )
          from public.kp_creator_orders co
          join public.kp_creators c on c.id = co.creator_id
          where co.order_id = o.id
        ), '[]'::jsonb)
      ) as order_record
    from public.kp_orders o
    where o.customer_user_id = v_actor
    order by o.created_at desc, o.id
    limit p_limit
  ) x;

  return jsonb_build_object(
    'legacy_orders_linked', v_linked,
    'orders', v_orders
  );
end;
$$;

revoke all on function public.kp_get_customer_order_history(integer)
  from public, anon, service_role;
grant execute on function public.kp_get_customer_order_history(integer)
  to authenticated;

comment on function public.kp_get_customer_order_history(integer) is
  'Returns a bounded customer-safe order history. Links legacy orders only by exact match to the authenticated user''s verified email; excludes contact, delivery-address, payment-provider and internal evidence fields.';

commit;
