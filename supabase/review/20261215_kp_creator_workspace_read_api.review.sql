-- KREATIVE POD — authenticated creator workspace read API
-- REVIEW ONLY. Apply after the foundation, operations, production eligibility,
-- payout structures and product discovery metrics. No production changes.
-- The caller supplies no creator ID: every result is derived from auth.uid()
-- and active kp_creator_members rows. Customer email/address/payment evidence
-- and cross-creator parent-order data are never returned.

begin;

create or replace function public.kp_get_creator_workspace()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_creators jsonb;
begin
  if v_actor is null then
    raise exception 'authenticated creator session required'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'creator_id', c.id,
      'slug', c.slug,
      'display_name', c.display_name,
      'membership_role', m.membership_role,
      'financial_access', (m.membership_role in ('owner','manager')),
      'overview', jsonb_build_object(
        'paid_sales_kes', case when m.membership_role in ('owner','manager') then coalesce((
          select sum(oi.unit_price_kes * oi.quantity)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          join public.kp_order_items oi on oi.creator_order_id = co.id
          where co.creator_id = c.id
        ),0)::bigint else null end,
        'paid_orders', case when m.membership_role in ('owner','manager') then (
          select count(distinct co.id)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          where co.creator_id = c.id
        ) else null end,
        'units_sold', case when m.membership_role in ('owner','manager') then coalesce((
          select sum(oi.quantity)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          join public.kp_order_items oi on oi.creator_order_id = co.id
          where co.creator_id = c.id
        ),0)::bigint else null end,
        'orders_to_fulfil', (
          select count(*)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          where co.creator_id = c.id
            and co.status in ('processing','awaiting_payment','exception')
        )
      ),
      'earnings', case when m.membership_role in ('owner','manager') then jsonb_build_object(
        'pending_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'pending'
        ),0)::bigint,
        'available_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'available'
        ),0)::bigint,
        'allocated_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'allocated'
        ),0)::bigint,
        'paid_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'paid'
        ),0)::bigint
      ) else null end,
      'sales', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(s.row_data order by s.created_at desc)
        from (
          select o.created_at,
            jsonb_build_object(
              'order_id', o.id,
              'order_number', o.order_number,
              'created_at', o.created_at,
              'payment_state', 'verified',
              'item_id', oi.id,
              'product_id', oi.product_id,
              'title', oi.product_title_snapshot,
              'sku', oi.sku_snapshot,
              'quantity', oi.quantity,
              'gross_kes', oi.unit_price_kes * oi.quantity,
              'commission_kes', round(
                oi.unit_price_kes * oi.quantity * oi.commission_bps_snapshot / 10000.0
              )::bigint,
              'ledger_entries', coalesce((
                select jsonb_agg(jsonb_build_object(
                  'entry_type', l.entry_type,
                  'amount_kes', l.amount_kes,
                  'eligibility_state', coalesce(latest.state,l.eligibility_state),
                  'created_at', l.created_at
                ) order by l.created_at,l.id)
                from public.kp_creator_ledger l
                left join lateral (
                  select e.state from public.kp_ledger_state_events e
                  where e.ledger_entry_id=l.id
                  order by e.event_sequence desc limit 1
                ) latest on true
                where l.order_item_id=oi.id and l.creator_id=c.id
              ),'[]'::jsonb)
            ) as row_data
          from public.kp_creator_orders co
          join public.kp_orders o on o.id=co.order_id
          join public.kp_payments pay on pay.order_id=o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id=pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state='verified'
          join public.kp_order_items oi on oi.creator_order_id=co.id
          where co.creator_id=c.id
          order by o.created_at desc,oi.created_at desc
          limit 250
        ) s
      ),'[]'::jsonb) else null end,
      'orders', coalesce((
        select jsonb_agg(x.order_data order by x.created_at desc)
        from (
          select co.created_at,
            jsonb_build_object(
              'creator_order_id',co.id,
              'order_number',o.order_number,
              'payment_state',o.payment_state,
              'status',co.status,
              'created_at',co.created_at,
              'items',coalesce((
                select jsonb_agg(jsonb_build_object(
                  'item_id',oi.id,'product_id',oi.product_id,
                  'title',oi.product_title_snapshot,'sku',oi.sku_snapshot,
                  'quantity',oi.quantity,'unit_price_kes',oi.unit_price_kes
                ) order by oi.created_at,oi.id)
                from public.kp_order_items oi
                where oi.creator_order_id=co.id and oi.creator_id=c.id
              ),'[]'::jsonb),
              'timeline',coalesce((
                select jsonb_agg(jsonb_build_object(
                  'event',fe.event_type,'occurred_at',fe.occurred_at,
                  'reason',fe.reason,'confirmation_source',fe.confirmation_source
                ) order by fe.occurred_at,fe.id)
                from public.kp_fulfilment_events fe
                where fe.creator_order_id=co.id
              ),'[]'::jsonb)
            ) as order_data
          from public.kp_creator_orders co
          join public.kp_orders o on o.id=co.order_id
          where co.creator_id=c.id
          order by co.created_at desc,co.id
          limit 100
        ) x
      ),'[]'::jsonb),
      'payouts', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(jsonb_build_object(
          'payout_item_id',pi.id,
          'batch_id',b.id,
          'payout_date',b.payout_date,
          'cutoff_at',b.cutoff_at,
          'batch_state',b.state,
          'amount_kes',pi.amount_kes,
          'created_at',pi.created_at
        ) order by b.payout_date desc,pi.created_at desc)
        from public.kp_payout_items pi
        join public.kp_payout_batches b on b.id=pi.batch_id
        where pi.creator_id=c.id
      ),'[]'::jsonb) else null end,
      'performance', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(jsonb_build_object(
          'product_id',p.id,
          'title',p.title,
          'views_7d',dm.engaged_visitors_7d,
          'views_30d',dm.engaged_visitors_30d,
          'cart_visitors_30d',dm.cart_visitors_30d,
          'units_7d',dm.net_units_7d,
          'units_30d',dm.net_units_30d,
          'orders_30d',dm.net_orders_30d,
          'units_all_time',dm.net_units_all_time,
          'attributed_orders_30d',dm.attributed_orders_30d
        ) order by dm.popularity_score_30d desc,p.title)
        from public.kp_products p
        join public.kp_product_discovery_metrics dm on dm.product_id=p.id
        where p.creator_id=c.id
      ),'[]'::jsonb) else null end
    ) order by c.display_name
  ),'[]'::jsonb)
  into v_creators
  from public.kp_creator_members m
  join public.kp_creators c on c.id=m.creator_id
  where m.user_id=v_actor and m.status='active';

  return jsonb_build_object(
    'authenticated_user_id',v_actor,
    'creators',v_creators,
    'generated_at',clock_timestamp()
  );
end;
$$;

revoke all on function public.kp_get_creator_workspace() from public,anon,authenticated;
grant execute on function public.kp_get_creator_workspace() to authenticated;
comment on function public.kp_get_creator_workspace() is
  'Creator-scoped workspace projection. Creator identity is derived only from auth.uid() and active kp_creator_members; never accepts a client creator ID. Excludes customer contact/address and payment-provider secrets.';

commit;
