-- pgTAP integration test template. Run ONLY in an isolated Supabase test database.
-- A fixture/bootstrap script must create both creators and products, then set:
-- kp.test.creator_a_user, kp.test.creator_b_user,
-- kp.test.creator_a_id, kp.test.creator_b_id, kp.test.product_b_id.
begin;
create extension if not exists pgtap;
select plan(5);

-- Authenticate as Creator A using Supabase's request JWT claim.
select set_config('request.jwt.claim.sub', current_setting('kp.test.creator_a_user'), true);
set local role authenticated;

select is(
  (select count(*)::integer from public.kp_products
   where creator_id = current_setting('kp.test.creator_a_id')::uuid),
  1,
  'Creator A can read their own product'
);

select is(
  (select count(*)::integer from public.kp_products
   where creator_id = current_setting('kp.test.creator_b_id')::uuid),
  0,
  'Creator A cannot read Creator B products'
);

-- UPDATE must be blocked by both USING and WITH CHECK ownership predicates.
select is(
  (with changed as (
     update public.kp_products
     set title = title || ' [unauthorized]'
     where id = current_setting('kp.test.product_b_id')::uuid
     returning id
   ) select count(*)::integer from changed),
  0,
  'Creator A cannot update Creator B product by UUID'
);

-- No INSERT grant/policy exists for creator ledger writes.
select throws_ok(
  format(
    'insert into public.kp_creator_ledger (creator_id, entry_type, amount_kes, idempotency_key) values (%L, %L, 1, %L)',
    current_setting('kp.test.creator_b_id'),
    'sale_available',
    'rls-test-forbidden-ledger-' || txid_current()
  ),
  '42501',
  null,
  'Creator A cannot insert a ledger entry for Creator B'
);

-- Authenticated creator cannot read the other creator's ledger.
select is(
  (select count(*)::integer from public.kp_creator_ledger
   where creator_id = current_setting('kp.test.creator_b_id')::uuid),
  0,
  'Creator A cannot read Creator B ledger'
);

select * from finish();
rollback;
