-- End-to-end database contract tests for the trusted checkout RPCs.
-- Run after kp2-assertions.sql against a disposable PostgreSQL 17 database.
insert into public.kp_creators(id,display_name,slug,status)
values ('10000000-0000-4000-8000-000000000002','Second Creator','second-creator','active');
insert into public.kp_products(id,creator_id,title,slug,price_kes,status)
values ('20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000002','Second CI Product','second-ci-product',700,'published');
insert into public.kp_product_variants(id,product_id,title)
values ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','Large');
insert into public.kp_variant_inventory(variant_id,on_hand,reserved)
values ('30000000-0000-4000-8000-000000000002',2,0);

do $$
declare
  first_order jsonb;
  second_order jsonb;
  first_ref text;
  second_ref text;
  first_id uuid;
  creator_splits integer;
  item_count integer;
  paid boolean;
  stock integer;
  reserved_count integer;
begin
  -- One cart, two creators; prices must be read from database, never from browser.
  first_order := public.kp_create_checkout(
    '[{"variant_id":"30000000-0000-4000-8000-000000000001","quantity":1},{"variant_id":"30000000-0000-4000-8000-000000000002","quantity":1}]'::jsonb,
    'buyer@example.com', null, 0
  );
  first_ref := first_order->>'reference';
  first_id := (first_order->>'order_id')::uuid;
  if (first_order->>'amount_kes')::integer <> 1200 then
    raise exception 'Server price validation failed: expected KES 1200, got %', first_order->>'amount_kes';
  end if;
  select count(*) into creator_splits from public.kp_creator_orders where order_id=first_id;
  select count(*) into item_count from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id where co.order_id=first_id;
  if creator_splits <> 2 or item_count <> 2 then raise exception 'Multi-creator order split failed'; end if;

  -- Successful payment finalizes stock exactly once even if webhook is replayed.
  paid := public.kp_finalize_paystack_payment(first_ref,'{"event":"charge.success"}'::jsonb);
  if not paid then raise exception 'First successful payment finalization failed'; end if;
  paid := public.kp_finalize_paystack_payment(first_ref,'{"event":"charge.success"}'::jsonb);
  if not paid then raise exception 'Duplicate payment notification was not idempotent'; end if;
  if (select status from public.kp_orders where id=first_id) <> 'paid' then raise exception 'Parent order not paid'; end if;
  if (select on_hand from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001') <> 4 then raise exception 'First variant stock was not decremented exactly once'; end if;
  if (select on_hand from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000002') <> 1 then raise exception 'Second variant stock was not decremented exactly once'; end if;

  -- Failed Paystack initialization cancels unpaid order and releases reservations.
  second_order := public.kp_create_checkout(
    '[{"variant_id":"30000000-0000-4000-8000-000000000002","quantity":1}]'::jsonb,
    'buyer@example.com', null, 0
  );
  second_ref := second_order->>'reference';
  if not public.kp_cancel_unpaid_checkout(second_ref) then raise exception 'Failed initialization cancellation did not run'; end if;
  if (select status from public.kp_payment_attempts where provider_reference=second_ref) <> 'abandoned' then raise exception 'Failed payment attempt not abandoned'; end if;
  select on_hand,reserved into stock,reserved_count from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000002';
  if stock <> 1 or reserved_count <> 0 then raise exception 'Failed payment did not release reservation'; end if;
end;
$$;
