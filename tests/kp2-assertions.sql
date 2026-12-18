do $$
declare
  expected text[] := array[
    'kp_profiles','kp_creator_applications','kp_creators','kp_creator_memberships',
    'kp_marketplace_admins','kp_categories','kp_products','kp_product_variants',
    'kp_variant_inventory','kp_orders','kp_creator_orders','kp_order_items',
    'kp_payment_attempts','kp_webhook_events','kp_financial_ledger','kp_payout_batches',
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
end $$;
