-- KREATIVE POD creator isolation and write-boundary pgTAP template.
-- RUN ONLY against an isolated local/free development database.
-- Never run against the live production project.
--
-- A trusted fixture script must create non-financial identity/catalogue fixtures
-- and set the following session settings before this file is run:
-- kp.test.creator_a_user, kp.test.creator_b_user,
-- kp.test.creator_a_id, kp.test.creator_b_id,
-- kp.test.product_a_id, kp.test.product_b_id.
-- No order/payment/ledger fixtures are needed for these authorization tests.

begin;
create extension if not exists pgtap;
select plan(10);

-- Authenticate as Creator A using a real fixture Auth UUID.
select set_config('request.jwt.claim.sub', current_setting('kp.test.creator_a_user'), true);
select set_config('request.jwt.claims',
  json_build_object('sub', current_setting('kp.test.creator_a_user'), 'role', 'authenticated')::text,
  true);
set local role authenticated;

select is(
  (select count(*)::integer from public.kp_products
   where id = current_setting('kp.test.product_a_id')::uuid),
  1,
  'Creator A can read their own product'
);

select is(
  (select count(*)::integer from public.kp_products
   where id = current_setting('kp.test.product_b_id')::uuid),
  0,
  'Creator A cannot read Creator B product by UUID'
);

select is(
  (with changed as (
     update public.kp_products
     set title = title || ' [unauthorized]'
     where id = current_setting('kp.test.product_b_id')::uuid
     returning id
   ) select count(*)::integer from changed),
  0,
  'Creator A cannot update Creator B product'
);

select throws_ok(
  format(
    'update public.kp_products set creator_id = %L where id = %L',
    current_setting('kp.test.creator_b_id'),
    current_setting('kp.test.product_a_id')
  ),
  '42501',
  null,
  'Creator A cannot reassign an owned product to Creator B'
);

select throws_ok(
  format(
    'insert into public.kp_creator_ledger (creator_id, entry_type, amount_kes, idempotency_key) values (%L, %L, 1, %L)',
    current_setting('kp.test.creator_b_id'),
    'sale_available',
    'rls-test-forbidden-ledger-' || txid_current()
  ),
  '42501',
  null,
  'Creator A cannot insert a ledger entry'
);

select throws_ok(
  format(
    'insert into public.kp_creator_members (creator_id, user_id, membership_role, status) values (%L, %L, %L, %L)',
    current_setting('kp.test.creator_b_id'),
    current_setting('kp.test.creator_a_user'),
    'owner',
    'active'
  ),
  '42501',
  null,
  'Creator A cannot grant themselves membership in Creator B'
);

select ok(
  not has_table_privilege(current_user, 'public.kp_payments', 'select'),
  'Creator session has no direct SELECT privilege on raw payments'
);

select ok(
  not has_table_privilege(current_user, 'public.kp_webhook_events', 'insert'),
  'Creator session has no direct INSERT privilege on webhook events'
);

select ok(
  not has_table_privilege(current_user, 'public.kp_payout_transfers', 'select'),
  'Creator session has no direct SELECT privilege on payout transfer records'
);

select ok(
  not has_table_privilege(current_user, 'public.kp_product_reviews', 'insert'),
  'Creator session cannot directly insert reviews; guarded server action required'
);

select * from finish();
rollback;
