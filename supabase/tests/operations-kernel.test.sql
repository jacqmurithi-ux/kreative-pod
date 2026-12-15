begin;
insert into auth.users(id,email) values
('00000000-0000-4000-8000-000000000001','creator@example.test'),
('00000000-0000-4000-8000-000000000002','other@example.test'),
('00000000-0000-4000-8000-000000000003','buyer@example.test')
on conflict do nothing;
insert into public.kp_creators(id,slug,display_name,status)
values('00000000-0000-4000-8000-000000000010','test-creator','Test Creator','active');
insert into public.kp_creators(id,slug,display_name,status)
values('00000000-0000-4000-8000-000000000011','other-creator','Other Creator','active');
insert into public.kp_creator_members(creator_id,user_id,membership_role,status)
values
('00000000-0000-4000-8000-000000000010','00000000-0000-4000-8000-000000000001','owner','active'),
('00000000-0000-4000-8000-000000000011','00000000-0000-4000-8000-000000000002','owner','active');
insert into public.kp_products(id,creator_id,title,slug,price_kes,status)
values('00000000-0000-4000-8000-000000000021',
       '00000000-0000-4000-8000-000000000011','Other product','other-product',1500,'published');
insert into public.kp_commission_rules(version,rate_bps,active_from)
values(1,1000,now()-interval '1 day');
insert into public.kp_products(id,creator_id,title,slug,price_kes,status)
values('00000000-0000-4000-8000-000000000020',
       '00000000-0000-4000-8000-000000000010','Test product','test-product',1000,'published');
insert into public.kp_product_variants(id,product_id,creator_id,sku,attributes,price_override_kes)
values('00000000-0000-4000-8000-000000000030','00000000-0000-4000-8000-000000000020',
       '00000000-0000-4000-8000-000000000010','TEST-DEFAULT','{}'::jsonb,null);
insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved)
values('00000000-0000-4000-8000-000000000030',5,0);
insert into public.kp_product_variants(id,product_id,creator_id,sku,attributes,price_override_kes)
values
('00000000-0000-4000-8000-000000000031','00000000-0000-4000-8000-000000000020',
 '00000000-0000-4000-8000-000000000010','TEST-PREMIUM','{"size":"XL"}'::jsonb,1200),
('00000000-0000-4000-8000-000000000032','00000000-0000-4000-8000-000000000021',
 '00000000-0000-4000-8000-000000000011','OTHER-SELLER','{}'::jsonb,null);
insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved)
values('00000000-0000-4000-8000-000000000031',3,0),
      ('00000000-0000-4000-8000-000000000032',2,0);

do $$
declare
  v_checkout jsonb;
  v_replay jsonb;
  v_payment_ref text;
  v_order_id uuid;
  v_failed_checkout jsonb;
  v_failed_ref text;
  v_duplicate jsonb;
  v_expiry_checkout jsonb;
  v_production_result jsonb;
  v_creator_order_id uuid;
  v_expired integer;
  v_count integer;
begin
  v_checkout := private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":2}]'::jsonb,
    null,'buyer@example.test',repeat('a',64),'test-idem-001',repeat('b',64)
  );
  v_order_id := (v_checkout->>'order_id')::uuid;
  if v_checkout->>'amount_kes' <> '2000' then raise exception 'checkout total incorrect'; end if;
  -- A second variant of the same product has its own stock and price snapshot.
  v_failed_checkout := private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000031","quantity":1}]'::jsonb,
    null,'buyer@example.test',repeat('9',64),'test-variant-price-001',repeat('8',64)
  );
  if v_failed_checkout->>'amount_kes'<>'1200' then raise exception 'variant price override was ignored'; end if;
  if (select unit_price_kes from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=(v_failed_checkout->>'order_id')::uuid)<>1200 then
    raise exception 'variant price snapshot missing';
  end if;
  if (select quantity_reserved from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000031')<>1
     or (select quantity_reserved from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030')<>2 then
    raise exception 'variant reservations were not isolated by variant';
  end if;
  begin
    perform private.kp_create_checkout(
      '[{"product_id":"00000000-0000-4000-8000-000000000021","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
      null,'buyer@example.test',repeat('7',64),'test-product-variant-mismatch',repeat('6',64)
    );
    raise exception 'mismatched product/variant pair was accepted';
  exception when sqlstate 'P0002' then null;
  end;
  if (select attributes->>'size' from public.kp_product_variants where id='00000000-0000-4000-8000-000000000031')<>'XL' then
    raise exception 'variant attributes fixture invalid';
  end if;
  -- Cross-creator variant/product combinations must be rejected by the composite FK.
  begin
    insert into public.kp_order_items(creator_order_id,creator_id,product_id,variant_id,product_title_snapshot,
      variant_attributes_snapshot,unit_price_kes,quantity,commission_bps_snapshot)
    select co.id,'00000000-0000-4000-8000-000000000010','00000000-0000-4000-8000-000000000020',
      '00000000-0000-4000-8000-000000000032','invalid cross-creator line','{}'::jsonb,1,1,0
    from public.kp_creator_orders co where co.order_id=v_order_id;
    raise exception 'cross-creator variant/product mismatch was accepted';
  exception when sqlstate '23503' then null;
  end;
  if v_checkout->>'replayed' <> 'false' then raise exception 'first checkout incorrectly replayed'; end if;

  v_replay := private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":2}]'::jsonb,
    null,'buyer@example.test',repeat('a',64),'test-idem-001',repeat('b',64)
  );
  if v_replay->>'replayed' <> 'true' or (v_replay->>'order_id')::uuid <> v_order_id then
    raise exception 'idempotent retry did not return original order';
  end if;

  begin
    perform private.kp_create_checkout(
      '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
      null,'buyer@example.test',repeat('a',64),'test-idem-001',repeat('c',64)
    );
    raise exception 'idempotency payload mismatch was accepted';
  exception when sqlstate '22023' then null;
  end;

  select provider_reference into strict v_payment_ref
  from public.kp_payments where order_id=v_order_id;
  v_duplicate := private.kp_record_verified_payment(
    'paystack-event-001',repeat('d',64),v_payment_ref,2000,'KES','verified',now()
  );
  if v_duplicate->>'duplicate' <> 'false' then raise exception 'first payment event marked duplicate'; end if;

  v_duplicate := private.kp_record_verified_payment(
    'paystack-event-001',repeat('d',64),v_payment_ref,2000,'KES','verified',now()
  );
  if v_duplicate->>'duplicate' <> 'true' then raise exception 'duplicate webhook was not idempotent'; end if;

  if (select quantity_on_hand from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030') <> 3 then
    raise exception 'stock was not deducted exactly once';
  end if;
  if (select quantity_reserved from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030') <> 0 then
    raise exception 'reservation was not cleared after payment';
  end if;
  select count(*) into v_count from public.kp_creator_ledger
  where order_item_id in (select id from public.kp_order_items where creator_order_id in
    (select id from public.kp_creator_orders where order_id=v_order_id));
  if v_count <> 1 then raise exception 'creator ledger entry missing or duplicated'; end if;
  if (select amount_kes from public.kp_creator_ledger limit 1) <> 1800 then
    raise exception 'creator net ledger amount incorrect';
  end if;

  v_failed_checkout := private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
    null,'buyer@example.test',repeat('e',64),'test-idem-002',repeat('f',64)
  );
  select provider_reference into strict v_failed_ref
  from public.kp_payments where order_id=(v_failed_checkout->>'order_id')::uuid;
  perform private.kp_record_verified_payment(
    'paystack-event-002',repeat('1',64),v_failed_ref,1000,'KES','failed',now()
  );
  if (select quantity_reserved from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030') <> 0 then
    raise exception 'failed payment did not release stock';
  end if;
  if (select quantity_on_hand from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030') <> 3 then
    raise exception 'failed payment incorrectly deducted stock';
  end if;

  begin
    perform private.kp_record_verified_payment(
      'paystack-event-late-success',repeat('4',64),v_failed_ref,1000,'KES','verified',now()
    );
    raise exception 'late success after failed payment was automatically accepted';
  exception when sqlstate '55000' then null;
  end;

  -- Paid does not mean cashout-ready until production is explicitly complete.
  select id into strict v_creator_order_id
  from public.kp_creator_orders where order_id=v_order_id;
  update public.kp_creator_orders set status='processing' where id=v_creator_order_id;

  insert into public.kp_delivery_clearance_events(
    creator_order_id,clearance_type,cleared,reason
  ) values(v_creator_order_id,'refund_dispute',false,'Test active dispute hold');

  begin
    perform public.kp_mark_production_complete(
      v_creator_order_id,'00000000-0000-4000-8000-000000000001',
      'Test production completed','test:evidence:production-001'
    );
    raise exception 'production completion ignored an active dispute hold';
  exception when sqlstate '55000' then null;
  end;

  insert into public.kp_delivery_clearance_events(
    creator_order_id,clearance_type,cleared,reason
  ) values(v_creator_order_id,'refund_dispute',true,'Test dispute cleared');
  insert into public.kp_delivery_clearance_events(
    creator_order_id,clearance_type,cleared,reason
  ) values(v_creator_order_id,'reconciliation',true,'Test reconciliation clear');

  v_production_result := public.kp_mark_production_complete(
    v_creator_order_id,'00000000-0000-4000-8000-000000000001',
    'Test production completed','test:evidence:production-001'
  );
  if v_production_result->>'completed' <> 'true'
     or v_production_result->>'ledger_entries_released' <> '1' then
    raise exception 'production completion did not release paid ledger earnings';
  end if;
  v_production_result := public.kp_mark_production_complete(
    v_creator_order_id,'00000000-0000-4000-8000-000000000001',
    'Duplicate production completion','test:evidence:production-001'
  );
  if v_production_result->>'replayed' <> 'true' then
    raise exception 'production completion retry was not idempotent';
  end if;

  if (select state from public.kp_ledger_state_events
      where ledger_entry_id in (
        select id from public.kp_creator_ledger
        where order_item_id in (select id from public.kp_order_items where creator_order_id=v_creator_order_id)
      )
      order by event_sequence desc limit 1) <> 'available' then
    raise exception 'paid production-complete earnings are not available';
  end if;
  if (select status from public.kp_creator_orders where id=v_creator_order_id) <> 'ready' then
    raise exception 'production completion did not move creator order to ready';
  end if;

  v_expiry_checkout := private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
    null,'buyer@example.test',repeat('2',64),'test-idem-003',repeat('3',64)
  );
  update public.kp_inventory_reservations
  set expires_at=now()-interval '1 minute'
  where order_id=(v_expiry_checkout->>'order_id')::uuid and state='held';
  v_expired := public.kp_expire_inventory_reservations(now());
  if v_expired <> 1 then raise exception 'reservation expiry worker did not expire one hold'; end if;
  if (select quantity_reserved from public.kp_variant_inventory where variant_id='00000000-0000-4000-8000-000000000030') <> 0 then
    raise exception 'expired reservation still occupies stock';
  end if;

  begin
    update public.kp_payment_state_events set state='failed' where provider_event_id='paystack-event-001';
    raise exception 'payment event mutation was allowed';
  exception when sqlstate '55000' then null;
  end;
end $$;


-- Verified-review eligibility, duplicate prevention and public privacy projection.
do $kp_test$
declare
  v_checkout jsonb;
  v_order_id uuid;
  v_payment_ref text;
  v_creator_order_id uuid;
  v_order_item_id uuid;
  v_review jsonb;
  v_review_id uuid;
  v_self_checkout jsonb;
  v_self_order uuid;
  v_self_payment text;
  v_self_creator_order uuid;
  v_self_item uuid;
  v_count integer;
  v_blocked boolean := false;
begin
  v_checkout:=private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
    '00000000-0000-4000-8000-000000000003','buyer@example.test',
    repeat('6',64),'review-buyer-001',repeat('7',64)
  );
  v_order_id:=(v_checkout->>'order_id')::uuid;
  select provider_reference into strict v_payment_ref from public.kp_payments where order_id=v_order_id;
  perform private.kp_record_verified_payment('review-payment-buyer',repeat('8',64),v_payment_ref,1000,'KES','verified',now());
  select id into strict v_creator_order_id from public.kp_creator_orders where order_id=v_order_id;
  select id into strict v_order_item_id from public.kp_order_items where creator_order_id=v_creator_order_id;
  update public.kp_creator_orders set status='delivered' where id=v_creator_order_id;
  insert into public.kp_delivery_confirmations(
    creator_order_id,confirmation_type,confirmed_by,confirmation_source,
    confirmed_at,refund_dispute_clear,reconciliation_clear
  ) values(v_creator_order_id,'delivery','00000000-0000-4000-8000-000000000003','customer',now(),true,true);

  insert into public.kp_delivery_clearance_events(
    creator_order_id,clearance_type,cleared,reason
  ) values(v_creator_order_id,'refund_dispute',false,'Test active review hold');
  begin
    perform public.kp_submit_verified_product_review(
      '00000000-0000-4000-8000-000000000003'::uuid,v_order_item_id,5::smallint,
      'Blocked while held','This must not be accepted yet.'
    );
  exception when sqlstate '55000' then
    v_blocked:=true;
  end;
  if not v_blocked then raise exception 'review submission ignored active refund/dispute hold'; end if;
  insert into public.kp_delivery_clearance_events(
    creator_order_id,clearance_type,cleared,reason
  ) values(v_creator_order_id,'refund_dispute',true,'Test review hold cleared');

  v_review:=public.kp_submit_verified_product_review(
    '00000000-0000-4000-8000-000000000003'::uuid,v_order_item_id,5::smallint,
    'Great quality','Exactly as described.'
  );
  if v_review->>'moderation_state'<>'pending' or v_review->>'verified_purchase'<>'true' then
    raise exception 'verified review was not created in pending moderation state';
  end if;
  v_review_id:=(v_review->>'review_id')::uuid;

  begin
    perform public.kp_submit_verified_product_review(
      '00000000-0000-4000-8000-000000000003'::uuid,v_order_item_id,4::smallint,'Duplicate','Second review'
    );
    raise exception 'duplicate review for same order line was accepted';
  exception when unique_violation then
  end;

  begin
    perform public.kp_submit_verified_product_review(
      '00000000-0000-4000-8000-000000000002'::uuid,v_order_item_id,4::smallint,'Wrong customer','Not the buyer'
    );
    raise exception 'non-customer was allowed to review purchase';
  exception when insufficient_privilege then
  end;

  -- The creator owner cannot review their own catalogue, even after a valid paid delivery.
  v_self_checkout:=private.kp_create_checkout(
    '[{"product_id":"00000000-0000-4000-8000-000000000020","variant_id":"00000000-0000-4000-8000-000000000030","quantity":1}]'::jsonb,
    '00000000-0000-4000-8000-000000000001','creator@example.test',
    repeat('9',64),'review-self-001',repeat('a',64)
  );
  v_self_order:=(v_self_checkout->>'order_id')::uuid;
  select provider_reference into strict v_self_payment from public.kp_payments where order_id=v_self_order;
  perform private.kp_record_verified_payment('review-payment-self',repeat('b',64),v_self_payment,1000,'KES','verified',now());
  select id into strict v_self_creator_order from public.kp_creator_orders where order_id=v_self_order;
  select id into strict v_self_item from public.kp_order_items where creator_order_id=v_self_creator_order;
  update public.kp_creator_orders set status='collected' where id=v_self_creator_order;
  insert into public.kp_delivery_confirmations(
    creator_order_id,confirmation_type,confirmed_by,confirmation_source,
    confirmed_at,refund_dispute_clear,reconciliation_clear
  ) values(v_self_creator_order,'collection','00000000-0000-4000-8000-000000000001','customer',now(),true,true);
  begin
    perform public.kp_submit_verified_product_review(
      '00000000-0000-4000-8000-000000000001'::uuid,v_self_item,5::smallint,'Self rating','Not allowed'
    );
    raise exception 'creator member self-review was accepted';
  exception when insufficient_privilege then
  end;

  -- A normal buyer cannot moderate reviews.
  begin
    perform public.kp_moderate_product_review(
      '00000000-0000-4000-8000-000000000003'::uuid,v_review_id,'visible','Unauthorized attempt'
    );
    raise exception 'non-moderator was allowed to moderate a review';
  exception when insufficient_privilege then null;
  end;

  -- Only a trusted marketplace moderator can make a review public.
  insert into public.kp_marketplace_admins(user_id,role,active)
  values('00000000-0000-4000-8000-000000000002','moderator',true);
  perform public.kp_moderate_product_review(
    '00000000-0000-4000-8000-000000000002'::uuid,v_review_id,'visible','Content checked'
  );

  select count(*) into v_count from public.kp_product_reviews_public
  where product_id='00000000-0000-4000-8000-000000000020';
  if v_count<>1 then raise exception 'public review projection did not expose exactly one approved review'; end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='kp_product_reviews_public'
      and column_name in ('customer_user_id','order_item_id','moderated_by','moderation_reason')
  ) then
    raise exception 'public review projection exposes private fields';
  end if;
  if (select rating_count from public.kp_product_rating_summary
      where product_id='00000000-0000-4000-8000-000000000020')<>1 then
    raise exception 'rating summary does not count only approved verified reviews';
  end if;
end $kp_test$;

-- Discovery metrics: deduplicated engagement plus verified net sales only.
do $kp_metrics_test$
declare
  v_link uuid;
  v_metrics record;
  v_order uuid;
  v_payment_ref text;
  v_amount bigint;
  v_initial_units bigint;
  v_target_units bigint;
  v_initial_orders bigint;
begin
  insert into public.kp_product_share_links(
    product_id,creator_id,token_sha256,created_by,label
  ) values(
    '00000000-0000-4000-8000-000000000020',
    '00000000-0000-4000-8000-000000000010',
    repeat('c',64),
    '00000000-0000-4000-8000-000000000001',
    'Metrics test'
  ) returning id into v_link;

  insert into public.kp_product_engagement_events(
    share_link_id,product_id,creator_id,event_type,event_key,visitor_sha256,occurred_at
  ) values
  (v_link,'00000000-0000-4000-8000-000000000020','00000000-0000-4000-8000-000000000010',
   'share_opened','metrics-open-1',repeat('d',64),now()),
  (v_link,'00000000-0000-4000-8000-000000000020','00000000-0000-4000-8000-000000000010',
   'product_viewed','metrics-view-1',repeat('d',64),now()),
  (v_link,'00000000-0000-4000-8000-000000000020','00000000-0000-4000-8000-000000000010',
   'add_to_cart','metrics-cart-1',repeat('e',64),now());

  select * into strict v_metrics
  from public.kp_product_discovery_metrics
  where product_id='00000000-0000-4000-8000-000000000020';

  if v_metrics.engaged_visitors_30d<>1 or v_metrics.cart_visitors_30d<>1 then
    raise exception 'engagement metrics did not deduplicate visitors by event class';
  end if;
  if v_metrics.net_units_30d<1 or v_metrics.net_orders_30d<1 then
    raise exception 'verified payment was not included in net sales metrics';
  end if;

  -- A later refund state must remove only that order's units from net sales;
  -- other independent verified orders for this product remain counted.
  select co.order_id,p.provider_reference,p.amount_kes into strict v_order,v_payment_ref,v_amount
  from public.kp_creator_orders co
  join public.kp_payments p on p.order_id=co.order_id
  join public.kp_order_items oi on oi.creator_order_id=co.id
  where oi.product_id='00000000-0000-4000-8000-000000000020'
    and co.status='ready'
  order by p.created_at desc limit 1;
  select coalesce(sum(oi.quantity),0) into v_target_units
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_order and oi.product_id='00000000-0000-4000-8000-000000000020';
  select net_units_30d,net_orders_30d into v_initial_units,v_initial_orders
  from public.kp_product_discovery_metrics
  where product_id='00000000-0000-4000-8000-000000000020';

  perform set_config('request.jwt.claim.role','service_role',true);
  perform private.kp_record_verified_payment(
    'metrics-refund-event',repeat('f',64),v_payment_ref,v_amount,'KES','refunded',now()
  );
  perform set_config('request.jwt.claim.role','',true);

  select * into strict v_metrics
  from public.kp_product_discovery_metrics
  where product_id='00000000-0000-4000-8000-000000000020';
  if v_metrics.net_units_30d<>v_initial_units-v_target_units
     or v_metrics.net_orders_30d<>v_initial_orders-1 then
    raise exception 'refund metrics mismatch: before units %, target units %, after units %, before orders %, after orders %, latest order state %, latest payment event %',
      v_initial_units,v_target_units,v_metrics.net_units_30d,v_initial_orders,v_metrics.net_orders_30d,
      (select payment_state from public.kp_orders where id=v_order),
      (select state||' @ '||created_at::text from public.kp_payment_state_events
       where payment_id=(select id from public.kp_payments where order_id=v_order)
       order by event_sequence desc limit 1);
  end if;
end
$kp_metrics_test$;

-- Creator A must not see Creator B's product or raw payment records.
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
do $$
begin
  if not exists(select 1 from public.kp_products where id='00000000-0000-4000-8000-000000000020') then
    raise exception 'creator cannot read own product';
  end if;
  if exists(select 1 from public.kp_products where id='00000000-0000-4000-8000-000000000021') then
    raise exception 'creator can read another creator product';
  end if;
  begin
    perform count(*) from public.kp_payments;
    raise exception 'authenticated role can read raw payments';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
