-- KREATIVE POD discovery metrics: recorded engagement + verified net sales.
-- REVIEW ONLY. Requires share attribution and operations kernel SQL.
-- No client-supplied counters, synthetic sales, or production writes.
begin;

create or replace view public.kp_product_discovery_metrics
with (security_barrier=true) as
with latest_payment_state as (
  select distinct on (payment_id)
    payment_id,state,created_at
  from public.kp_payment_state_events
  order by payment_id,created_at desc,id desc
),
verified_order_lines as (
  select
    oi.product_id,
    oi.quantity,
    co.order_id,
    max(pse.created_at) as verified_at
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  join public.kp_payments p on p.order_id=co.order_id
  join latest_payment_state lps on lps.payment_id=p.id and lps.state='verified'
  join public.kp_payment_state_events pse
    on pse.payment_id=p.id and pse.state='verified'
  group by oi.id,oi.product_id,oi.quantity,co.order_id
),
sales_metrics as (
  select
    product_id,
    coalesce(sum(quantity) filter (where verified_at >= now()-interval '7 days'),0)::bigint as net_units_7d,
    coalesce(sum(quantity) filter (where verified_at >= now()-interval '30 days'),0)::bigint as net_units_30d,
    count(distinct order_id) filter (where verified_at >= now()-interval '30 days')::bigint as net_orders_30d,
    coalesce(sum(quantity),0)::bigint as net_units_all_time
  from verified_order_lines
  group by product_id
),
engagement_metrics as (
  select
    product_id,
    count(distinct visitor_sha256) filter (
      where event_type in ('share_opened','product_viewed')
        and occurred_at >= now()-interval '7 days'
    )::bigint as engaged_visitors_7d,
    count(distinct visitor_sha256) filter (
      where event_type in ('share_opened','product_viewed')
        and occurred_at >= now()-interval '30 days'
    )::bigint as engaged_visitors_30d,
    count(distinct visitor_sha256) filter (
      where event_type='add_to_cart'
        and occurred_at >= now()-interval '30 days'
    )::bigint as cart_visitors_30d,
    count(*) filter (
      where event_type='purchase_attributed'
        and occurred_at >= now()-interval '30 days'
    )::bigint as attributed_orders_30d
  from public.kp_product_engagement_events
  where occurred_at >= now()-interval '30 days'
  group by product_id
)
select
  p.id as product_id,
  coalesce(e.engaged_visitors_7d,0)::bigint as engaged_visitors_7d,
  coalesce(e.engaged_visitors_30d,0)::bigint as engaged_visitors_30d,
  coalesce(e.cart_visitors_30d,0)::bigint as cart_visitors_30d,
  coalesce(s.net_units_7d,0)::bigint as net_units_7d,
  coalesce(s.net_units_30d,0)::bigint as net_units_30d,
  coalesce(s.net_orders_30d,0)::bigint as net_orders_30d,
  coalesce(s.net_units_all_time,0)::bigint as net_units_all_time,
  coalesce(e.attributed_orders_30d,0)::bigint as attributed_orders_30d,
  (
    coalesce(e.engaged_visitors_30d,0)*1
    + coalesce(e.cart_visitors_30d,0)*4
    + coalesce(s.net_orders_30d,0)*8
  )::bigint as popularity_score_30d
from public.kp_products p
left join engagement_metrics e on e.product_id=p.id
left join sales_metrics s on s.product_id=p.id;

revoke all on public.kp_product_discovery_metrics from public,anon,authenticated;
grant select on public.kp_product_discovery_metrics to anon,authenticated;

commit;
