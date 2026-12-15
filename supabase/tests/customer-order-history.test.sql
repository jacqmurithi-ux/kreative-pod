-- Customer-safe history and verified legacy-email linking tests.
\set ON_ERROR_STOP on
begin;

alter table auth.users add column if not exists email_confirmed_at timestamptz;

insert into auth.users(id,email,email_confirmed_at)
values
 ('00000000-0000-4000-8000-000000000101','buyer.history@example.test',now()),
 ('00000000-0000-4000-8000-000000000102','other.history@example.test',now()),
 ('00000000-0000-4000-8000-000000000103','unverified.history@example.test',null)
on conflict(id) do update set email=excluded.email,email_confirmed_at=excluded.email_confirmed_at;

insert into public.kp_creators(id,slug,display_name,status)
values('00000000-0000-4000-8000-000000000110','history-creator','History Creator','active')
on conflict(id) do nothing;

insert into public.kp_products(id,creator_id,title,slug,price_kes,status)
values('00000000-0000-4000-8000-000000000160',
       '00000000-0000-4000-8000-000000000110','Historical product','historical-product',1250,'published')
on conflict(id) do nothing;

insert into public.kp_product_variants(id,product_id,creator_id,sku,attributes,price_override_kes)
values('00000000-0000-4000-8000-000000000170',
       '00000000-0000-4000-8000-000000000160',
       '00000000-0000-4000-8000-000000000110','HIST-001','{"size":"M"}'::jsonb,null)
on conflict(id) do nothing;
insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved)
values('00000000-0000-4000-8000-000000000170',5,0)
on conflict(variant_id) do nothing;

insert into public.kp_migration_batches(id,source_system,source_snapshot_at,dry_run,state)
values('00000000-0000-4000-8000-000000000230','timau_union_fc_shop',now(),true,'planned')
on conflict(id) do nothing;

insert into public.kp_orders(
 id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at
) values
 ('00000000-0000-4000-8000-000000000120',null,null,'HIST-LEGACY-001','KES',2500,'verified',now()-interval '2 days'),
 ('00000000-0000-4000-8000-000000000121','00000000-0000-4000-8000-000000000102',null,'HIST-OTHER-001','KES',900,'verified',now()-interval '1 day')
on conflict(id) do nothing;

insert into public.kp_creator_orders(id,order_id,creator_id,status)
values('00000000-0000-4000-8000-000000000130',
       '00000000-0000-4000-8000-000000000120',
       '00000000-0000-4000-8000-000000000110','ready')
on conflict(id) do nothing;

insert into public.kp_order_items(
 id,creator_order_id,creator_id,product_id,variant_id,product_title_snapshot,
 sku_snapshot,variant_attributes_snapshot,unit_price_kes,quantity,commission_bps_snapshot
) values(
 '00000000-0000-4000-8000-000000000140',
 '00000000-0000-4000-8000-000000000130',
 '00000000-0000-4000-8000-000000000110',
 '00000000-0000-4000-8000-000000000160',
 '00000000-0000-4000-8000-000000000170',
 'Historical product','HIST-001','{"size":"M"}'::jsonb,1250,2,1000
)
on conflict(id) do nothing;

insert into public.kp_fulfilment_events(
 id,creator_order_id,event_type,occurred_at
) values(
 '00000000-0000-4000-8000-000000000150',
 '00000000-0000-4000-8000-000000000130',
 'ready',now()-interval '1 day'
)
on conflict(id) do nothing;

insert into private.kp_legacy_order_private_details(
 order_id,source_order_id,customer_name,customer_email,customer_phone,
 fulfillment_method,delivery_details,source_payload_sha256
) values(
 '00000000-0000-4000-8000-000000000120',
 '00000000-0000-4000-8000-000000000220',
 'Legacy Buyer',' Buyer.History@Example.Test ','0700000000',
 'collection','private pickup note',repeat('a',64)
)
on conflict(order_id) do update set customer_email=excluded.customer_email;

insert into public.kp_source_record_map(
 source_system,source_entity,source_record_id,target_entity,target_record_id,
 batch_id,source_payload_sha256
) values(
 'timau_union_fc_shop','shop_orders','00000000-0000-4000-8000-000000000220',
 'kp_orders','00000000-0000-4000-8000-000000000120',
 '00000000-0000-4000-8000-000000000230',repeat('a',64)
)
on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;

-- Verified account can claim the exact-email legacy order and sees a safe
-- customer-facing projection, including creator suborder, items and timeline.
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000101',true);
do $$
declare v jsonb;
begin
  v := public.kp_get_customer_order_history(50);
  if v->>'legacy_orders_linked' <> '1' then
    raise exception 'verified exact-email legacy order was not linked';
  end if;
  if jsonb_array_length(v->'orders') <> 1 then
    raise exception 'customer history did not return exactly one owned order';
  end if;
  if v#>>'{orders,0,order_number}' <> 'HIST-LEGACY-001' then
    raise exception 'customer history returned wrong order';
  end if;
  if v#>>'{orders,0,creator_orders,0,items,0,title}' <> 'Historical product' then
    raise exception 'customer history omitted safe item snapshot';
  end if;
  if v#>>'{orders,0,creator_orders,0,timeline,0,event}' <> 'ready' then
    raise exception 'customer history omitted fulfilment timeline';
  end if;
  if v::text like '%0700000000%' or v::text like '%private pickup note%' then
    raise exception 'customer history leaked protected contact or delivery details';
  end if;
  if v::text like '%provider_reference%' or v::text like '%payload%' then
    raise exception 'customer history leaked payment provider evidence';
  end if;
end $$;

-- Another authenticated customer cannot enumerate or retrieve the first
-- customer's order through the same function.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000102',true);
do $$
declare v jsonb;
begin
  v := public.kp_get_customer_order_history(50);
  if jsonb_array_length(v->'orders') <> 1
     or v#>>'{orders,0,order_number}' <> 'HIST-OTHER-001' then
    raise exception 'customer history leaked another customer order';
  end if;
end $$;

-- Unverified Auth email must not be used to claim legacy orders.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000103',true);
do $$
begin
  begin
    perform public.kp_get_customer_order_history(50);
    raise exception 'unverified email was allowed to access customer history';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;

do $$
declare v_event private.kp_customer_identity_link_events%rowtype;
begin
  select * into strict v_event
  from private.kp_customer_identity_link_events
  where order_id='00000000-0000-4000-8000-000000000120';
  if v_event.customer_user_id<>'00000000-0000-4000-8000-000000000101'
     or v_event.match_method<>'exact_verified_email'
     or v_event.verified_email_sha256<>
       encode(extensions.digest(convert_to('buyer.history@example.test','UTF8'),'sha256'),'hex') then
    raise exception 'verified-email identity link audit record is incorrect';
  end if;
  begin
    update private.kp_customer_identity_link_events
    set match_method='manual'
    where order_id=v_event.order_id;
    raise exception 'identity link audit row was mutable';
  exception when sqlstate '55000' then null;
  end;
end $$;

rollback;
