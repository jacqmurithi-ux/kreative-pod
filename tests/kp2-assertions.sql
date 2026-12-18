do $$
declare
  expected text[] := array[
    'kp_profiles','kp_creator_applications','kp_creators','kp_creator_memberships',
    'kp_marketplace_admins','kp_categories','kp_products','kp_product_variants',
    'kp_variant_inventory','kp_orders','kp_creator_orders','kp_order_items',
    'kp_payment_attempts','kp_webhook_events','kp_payment_reconciliations','kp_payment_reconciliation_events','kp_financial_ledger','kp_payout_batches',
    'kp_payout_items','kp_fulfilment_events','kp_reviews','kp_donations','kp_audit_events'
  ];
  missing text[];
  unprotected text[];
begin
  select array_agg(t) into missing
  from unnest(expected) t
  where to_regclass('public.'||t) is null;
  if missing is not null then raise exception 'Missing expected tables: %', missing; end if;

  select array_agg(c.relname) into unprotected
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname like 'kp_%' and c.relkind='r' and not c.relrowsecurity;
  if unprotected is not null then raise exception 'RLS not enabled: %', unprotected; end if;

  if not exists(select 1 from pg_indexes where schemaname='public' and indexname='kp_creator_applications_one_per_user') then
    raise exception 'One-application-per-user unique index missing';
  end if;
  if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='kp_variant_inventory' and column_name='reserved') then
    raise exception 'Variant reservation field missing';
  end if;
  if not exists(select 1 from information_schema.columns where table_schema='public' and table_name='kp_payment_attempts' and column_name='expires_at') then
    raise exception 'Payment expiry timestamp missing';
  end if;
  if to_regprocedure('public.kp_expire_unpaid_checkouts(integer)') is null then
    raise exception 'Payment expiry worker missing';
  end if;
  if to_regclass('public.kp_payment_reconciliation_events') is null then
    raise exception 'Reconciliation audit event table missing';
  end if;
  if to_regprocedure('public.kp_list_payment_reconciliations(text)') is null or
     to_regprocedure('public.kp_reconcile_payment_case(uuid,text,text,text)') is null then
    raise exception 'Audited reconciliation RPCs missing';
  end if;
  if not exists(select 1 from pg_trigger where tgname='kp_payment_reconciliation_events_immutable' and not tgisinternal) then
    raise exception 'Append-only reconciliation audit trigger missing';
  end if;
end $$;

-- Exercise atomic stock reservation and release against fixture rows.
insert into public.kp_creators(id,display_name,slug,status)
values ('10000000-0000-4000-8000-000000000001','CI Creator','ci-creator','active');
insert into public.kp_products(id,creator_id,title,slug,price_kes,status)
values ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','CI Product','ci-product',500,'published');
insert into public.kp_product_variants(id,product_id,title)
values ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','Default');
insert into public.kp_variant_inventory(variant_id,on_hand,reserved)
values ('30000000-0000-4000-8000-000000000001',5,0);

do $$
begin
  if not public.kp_reserve_variant_stock('30000000-0000-4000-8000-000000000001',3) then
    raise exception 'Expected reservation of 3 units to succeed';
  end if;
  if public.kp_reserve_variant_stock('30000000-0000-4000-8000-000000000001',3) then
    raise exception 'Oversell prevention failed';
  end if;
  if not public.kp_release_variant_stock('30000000-0000-4000-8000-000000000001',2) then
    raise exception 'Expected release of 2 units to succeed';
  end if;
  if (select reserved from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001') <> 1 then
    raise exception 'Reservation balance did not reconcile';
  end if;
end $$;

