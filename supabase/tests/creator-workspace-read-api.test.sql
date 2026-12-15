\set ON_ERROR_STOP on
begin;

do $fixture$
declare
  u1 uuid := '10000000-0000-4000-8000-000000000001';
  u2 uuid := '10000000-0000-4000-8000-000000000002';
  u3 uuid := '10000000-0000-4000-8000-000000000003';
  c1 uuid := '20000000-0000-4000-8000-000000000001';
  c2 uuid := '20000000-0000-4000-8000-000000000002';
  p1 uuid := '30000000-0000-4000-8000-000000000001';
  p2 uuid := '30000000-0000-4000-8000-000000000002';
  v1 uuid := '31000000-0000-4000-8000-000000000001';
  v2 uuid := '31000000-0000-4000-8000-000000000002';
  o1 uuid := '40000000-0000-4000-8000-000000000001';
  o2 uuid := '40000000-0000-4000-8000-000000000002';
  pay1 uuid := '41000000-0000-4000-8000-000000000001';
  pay2 uuid := '41000000-0000-4000-8000-000000000002';
  co1 uuid := '50000000-0000-4000-8000-000000000001';
  co2 uuid := '50000000-0000-4000-8000-000000000002';
  oi1 uuid := '60000000-0000-4000-8000-000000000001';
  oi2 uuid := '60000000-0000-4000-8000-000000000002';
  l1 uuid := '70000000-0000-4000-8000-000000000001';
  l2 uuid := '70000000-0000-4000-8000-000000000002';
  b1 uuid := '80000000-0000-4000-8000-000000000001';
begin
  insert into auth.users(id,email) values
    (u1,'creator-one@example.test'),(u2,'creator-two@example.test'),(u3,'creator-fulfilment@example.test')
  on conflict (id) do nothing;
  insert into public.kp_creators(id,slug,display_name,status) values
    (c1,'workspace-one-test','Workspace One','active'),
    (c2,'workspace-two-test','Workspace Two','active')
  on conflict (id) do nothing;
  insert into public.kp_creator_members(creator_id,user_id,membership_role,status) values
    (c1,u1,'owner','active'),(c2,u2,'owner','active'),(c1,u3,'fulfilment','active')
  on conflict (creator_id,user_id) do nothing;
  insert into public.kp_products(id,creator_id,title,slug,price_kes,currency,status) values
    (p1,c1,'Creator One Product','workspace-one-product',1000,'KES','published'),
    (p2,c2,'Creator Two Product','workspace-two-product',2000,'KES','published')
  on conflict (id) do nothing;
  insert into public.kp_product_variants(id,product_id,creator_id,sku,attributes,price_override_kes) values
    (v1,p1,c1,'WORKSPACE-ONE','{}'::jsonb,null),
    (v2,p2,c2,'WORKSPACE-TWO','{}'::jsonb,null)
  on conflict (id) do nothing;
  insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values
    (v1,4,0),(v2,3,0)
  on conflict (variant_id) do nothing;
  insert into public.kp_orders(id,customer_email,order_number,total_kes,payment_state) values
    (o1,'private-one@example.test','KP-WORKSPACE-ONE',1000,'pending'),
    (o2,'private-two@example.test','KP-WORKSPACE-TWO',2000,'pending')
  on conflict (id) do nothing;
  insert into public.kp_creator_orders(id,order_id,creator_id,status) values
    (co1,o1,c1,'processing'),(co2,o2,c2,'processing')
  on conflict (id) do nothing;

  insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,state)
  values
    (pay1,o1,'paystack','KP_WORKSPACE_ONE',1000,'KES','verified'),
    (pay2,o2,'paystack','KP_WORKSPACE_TWO',2000,'KES','verified')
  on conflict (id) do nothing;

  insert into public.kp_payment_state_events(
    payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
    provider_verified_at,payload_sha256
  ) values
    (pay1,'workspace-event-one','verified',1000,'KES','KP_WORKSPACE_ONE',now(),repeat('a',64)),
    (pay2,'workspace-event-two','verified',2000,'KES','KP_WORKSPACE_TWO',now(),repeat('b',64))
  on conflict (provider_event_id) do nothing;
  update public.kp_orders set payment_state='verified' where id in (o1,o2);
  insert into public.kp_order_items(
    id,creator_order_id,creator_id,product_id,variant_id,product_title_snapshot,
    sku_snapshot,variant_attributes_snapshot,unit_price_kes,quantity,commission_bps_snapshot
  ) values
    (oi1,co1,c1,p1,v1,'Creator One Product','WORKSPACE-ONE','{}'::jsonb,1000,1,1000),
    (oi2,co2,c2,p2,v2,'Creator Two Product','WORKSPACE-TWO','{}'::jsonb,2000,1,1000)
  on conflict (id) do nothing;
  insert into public.kp_creator_ledger(
    id,creator_id,order_item_id,entry_type,amount_kes,eligibility_state,idempotency_key
  ) values
    (l1,c1,oi1,'sale_pending',900,'pending','workspace-test-one'),
    (l2,c2,oi2,'sale_pending',1800,'pending','workspace-test-two')
  on conflict (id) do nothing;
  insert into public.kp_payout_batches(id,payout_date,cutoff_at,state)
  values (b1,current_date,now(),'draft') on conflict (id) do nothing;
  insert into public.kp_payout_items(batch_id,ledger_entry_id,creator_id,amount_kes)
  values (b1,l1,c1,900) on conflict (ledger_entry_id) do nothing;
end $fixture$;

set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $test$
declare result_json jsonb;
begin
  result_json := public.kp_get_creator_workspace();
  if jsonb_array_length(result_json->'creators') <> 1 then
    raise exception 'creator received another creator membership or no workspace';
  end if;
  if result_json::text like '%KP-WORKSPACE-TWO%'
     or result_json::text like '%Creator Two Product%'
     or result_json::text like '%private-two@example.test%' then
    raise exception 'creator workspace leaked another creator or customer private data';
  end if;
  if result_json#>>'{creators,0,creator_id}' <> '20000000-0000-4000-8000-000000000001' then
    raise exception 'creator workspace returned the wrong creator';
  end if;
  if (result_json#>>'{creators,0,overview,paid_sales_kes}')::bigint <> 1000 then
    raise exception 'verified sales aggregate is incorrect';
  end if;
  if (result_json#>>'{creators,0,earnings,pending_kes}')::bigint <> 900 then
    raise exception 'pending ledger aggregate is incorrect';
  end if;
  if jsonb_array_length(result_json#>'{creators,0,payouts}') <> 1 then
    raise exception 'creator payout history is missing its own payout item';
  end if;
  if jsonb_array_length(result_json#>'{creators,0,sales}') <> 1
     or jsonb_array_length(result_json#>'{creators,0,orders}') <> 1 then
    raise exception 'creator sales or fulfilment order projection is incomplete';
  end if;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
  result_json := public.kp_get_creator_workspace();
  if result_json#>>'{creators,0,financial_access}' <> 'false'
     or result_json#>'{creators,0,earnings}' <> 'null'::jsonb
     or result_json#>'{creators,0,sales}' <> 'null'::jsonb
     or result_json#>'{creators,0,payouts}' <> 'null'::jsonb
     or jsonb_array_length(result_json#>'{creators,0,orders}') <> 1 then
    raise exception 'fulfilment-only membership received financial data or lost its own order access';
  end if;
  perform set_config('request.jwt.claim.sub','',true);
  begin
    perform public.kp_get_creator_workspace();
    raise exception 'anonymous invocation unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end $test$;

rollback;
