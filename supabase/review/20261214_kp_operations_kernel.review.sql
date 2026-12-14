-- KREATIVE POD — OPERATIONS KERNEL (REVIEW ONLY)
-- Depends on:
--   1) kp-marketplace-foundation-consolidated.review.sql
--   2) kp-marketplace-stage1-onboarding-migration-addendum.review.sql
-- NOT VALIDATED. DO NOT APPLY TO PRODUCTION.
-- This layer keeps payment and ledger history append-only. Mutable status columns
-- in the foundation are treated as compatibility snapshots, never the source of truth.

begin;

create table if not exists public.kp_payment_state_events (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.kp_payments(id) on delete restrict,
  provider_event_id text not null,
  state text not null check (state in ('initialized','verified','failed','refunded','disputed')),
  amount_kes bigint not null check (amount_kes >= 0),
  currency text not null check (currency = 'KES'),
  provider_reference text not null,
  provider_verified_at timestamptz,
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  unique (provider_event_id),
  unique (payment_id, provider_event_id)
);
create index if not exists kp_payment_state_events_latest_idx
  on public.kp_payment_state_events(payment_id, created_at desc);

create table if not exists public.kp_ledger_state_events (
  id uuid primary key default gen_random_uuid(),
  ledger_entry_id uuid not null references public.kp_creator_ledger(id) on delete restrict,
  state text not null check (state in ('pending','held','available','allocated','paid','reversed')),
  reason_code text not null,
  reference_id uuid,
  actor_user_id uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index if not exists kp_ledger_state_events_latest_idx
  on public.kp_ledger_state_events(ledger_entry_id, created_at desc);

create table if not exists public.kp_delivery_clearance_events (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id) on delete restrict,
  clearance_type text not null check (clearance_type in ('refund_dispute','reconciliation')),
  cleared boolean not null,
  reason text not null,
  actor_user_id uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index if not exists kp_delivery_clearance_latest_idx
  on public.kp_delivery_clearance_events(creator_order_id, clearance_type, created_at desc);

create table if not exists public.kp_payment_webhook_receipts (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider = 'paystack'),
  provider_event_id text not null unique,
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  received_at timestamptz not null default now()
);

alter table public.kp_payment_state_events enable row level security;
alter table public.kp_ledger_state_events enable row level security;
alter table public.kp_delivery_clearance_events enable row level security;
alter table public.kp_payment_webhook_receipts enable row level security;
revoke all privileges on public.kp_payment_state_events, public.kp_ledger_state_events,
  public.kp_delivery_clearance_events, public.kp_payment_webhook_receipts
from anon, authenticated;

create or replace function private.kp_create_checkout(
  p_items jsonb,
  p_customer_user_id uuid,
  p_customer_email text,
  p_scope_sha256 text,
  p_idempotency_key text,
  p_request_sha256 text
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_order_id uuid;
  v_order_number text;
  v_payment_reference text;
  v_total bigint := 0;
  v_rate integer;
  v_creator record;
  v_item record;
  v_product public.kp_products%rowtype;
  v_inventory public.kp_inventory%rowtype;
  v_creator_order_id uuid;
  v_existing public.kp_checkout_idempotency%rowtype;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 50 then
    raise exception 'invalid checkout items' using errcode = '22023';
  end if;
  if p_scope_sha256 !~ '^[0-9a-f]{64}$' or p_request_sha256 !~ '^[0-9a-f]{64}$'
     or nullif(btrim(p_idempotency_key), '') is null
     or length(p_idempotency_key) > 200 then
    raise exception 'invalid idempotency metadata' using errcode = '22023';
  end if;
  if p_customer_email is null or p_customer_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'valid customer email required' using errcode = '22023';
  end if;

  insert into public.kp_checkout_idempotency(scope_sha256,idempotency_key,request_sha256)
  values (p_scope_sha256,p_idempotency_key,p_request_sha256)
  on conflict (scope_sha256,idempotency_key) do nothing;
  select * into strict v_existing from public.kp_checkout_idempotency
  where scope_sha256=p_scope_sha256 and idempotency_key=p_idempotency_key for update;
  if v_existing.request_sha256 <> p_request_sha256 then
    raise exception 'idempotency key reused with different request' using errcode = '22023';
  end if;
  if v_existing.state = 'completed' then
    return jsonb_build_object('order_id',v_existing.order_id,'replayed',true);
  end if;

  select rate_bps into v_rate from public.kp_commission_rules
  where active_from <= now() and (active_until is null or active_until > now())
  order by active_from desc limit 1;
  if v_rate is null then raise exception 'no active commission rule' using errcode = '55000'; end if;

  -- Lock inventory rows in stable product-id order to reduce deadlocks.
  for v_item in
    select x.product_id, sum(x.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
    group by x.product_id order by x.product_id
  loop
    if v_item.product_id is null or v_item.quantity is null or v_item.quantity < 1 then
      raise exception 'invalid product quantity' using errcode = '22023';
    end if;
    select * into v_product from public.kp_products
    where id=v_item.product_id and status='published' for share;
    if not found then raise exception 'product unavailable' using errcode = 'P0002'; end if;
    if not exists(select 1 from public.kp_creators c where c.id=v_product.creator_id and c.status='active') then
      raise exception 'creator unavailable' using errcode = 'P0002';
    end if;
    select * into v_inventory from public.kp_inventory
    where product_id=v_item.product_id for update;
    if not found or v_inventory.quantity_on_hand - v_inventory.quantity_reserved < v_item.quantity then
      raise exception 'insufficient stock' using errcode = '23514';
    end if;
    v_total := v_total + v_product.price_kes * v_item.quantity;
  end loop;
  if v_total <= 0 then raise exception 'order total must be positive' using errcode = '22023'; end if;

  v_order_number := 'KP-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  v_payment_reference := 'KP_' || replace(gen_random_uuid()::text,'-','');
  insert into public.kp_orders(customer_user_id,customer_email,order_number,total_kes,payment_state)
  values (p_customer_user_id,lower(btrim(p_customer_email)),v_order_number,v_total,'pending')
  returning id into v_order_id;

  for v_creator in
    select p.creator_id from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
    join public.kp_products p on p.id=x.product_id
    group by p.creator_id order by p.creator_id
  loop
    insert into public.kp_creator_orders(order_id,creator_id,status)
    values(v_order_id,v_creator.creator_id,'awaiting_payment')
    returning id into v_creator_order_id;

    for v_item in
      select x.product_id,sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id uuid,quantity integer)
      join public.kp_products p on p.id=x.product_id
      where p.creator_id=v_creator.creator_id
      group by x.product_id order by x.product_id
    loop
      select * into v_product from public.kp_products where id=v_item.product_id;
      insert into public.kp_order_items(
        creator_order_id,creator_id,product_id,product_title_snapshot,
        unit_price_kes,quantity,commission_bps_snapshot
      ) values (
        v_creator_order_id,v_creator.creator_id,v_product.id,v_product.title,
        v_product.price_kes,v_item.quantity,v_rate
      );
      update public.kp_inventory
      set quantity_reserved=quantity_reserved+v_item.quantity,updated_at=now()
      where product_id=v_item.product_id;
      insert into public.kp_inventory_reservations(order_id,product_id,quantity,expires_at)
      values(v_order_id,v_item.product_id,v_item.quantity,now()+interval '20 minutes');
      insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
      values(v_item.product_id,'reserve',v_item.quantity,'order',v_order_id,'Checkout stock reservation');
    end loop;
  end loop;

  insert into public.kp_payments(order_id,provider,provider_reference,amount_kes,currency,state)
  values(v_order_id,'paystack',v_payment_reference,v_total,'KES','pending');
  update public.kp_checkout_idempotency
  set order_id=v_order_id,state='completed',completed_at=now()
  where id=v_existing.id;
  return jsonb_build_object(
    'order_id',v_order_id,'order_number',v_order_number,
    'payment_reference',v_payment_reference,'amount_kes',v_total,'currency','KES','replayed',false
  );
end;
$$;

create or replace function private.kp_record_verified_payment(
  p_provider_event_id text,
  p_payload_sha256 text,
  p_provider_reference text,
  p_amount_kes bigint,
  p_currency text,
  p_state text,
  p_provider_verified_at timestamptz
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_payment public.kp_payments%rowtype;
  v_receipt public.kp_payment_webhook_receipts%rowtype;
  v_event_id uuid;
  v_res public.kp_inventory_reservations%rowtype;
  v_item record;
begin
  if p_provider_event_id is null or p_provider_event_id = ''
     or p_payload_sha256 !~ '^[0-9a-f]{64}$'
     or p_state not in ('verified','failed','refunded','disputed')
     or p_currency <> 'KES' then
    raise exception 'invalid verified payment event' using errcode='22023';
  end if;

  insert into public.kp_payment_webhook_receipts(provider,provider_event_id,payload_sha256)
  values('paystack',p_provider_event_id,p_payload_sha256)
  on conflict(provider_event_id) do nothing;
  select * into strict v_receipt from public.kp_payment_webhook_receipts
  where provider_event_id=p_provider_event_id for update;
  if v_receipt.payload_sha256 <> p_payload_sha256 then
    raise exception 'provider event id payload conflict' using errcode='23505';
  end if;

  select * into strict v_payment from public.kp_payments
  where provider_reference=p_provider_reference for update;
  if v_payment.amount_kes <> p_amount_kes or v_payment.currency <> p_currency then
    raise exception 'verified payment amount or currency mismatch' using errcode='23514';
  end if;
  if exists(select 1 from public.kp_payment_state_events
            where provider_event_id=p_provider_event_id) then
    return jsonb_build_object('duplicate',true,'order_id',v_payment.order_id);
  end if;

  insert into public.kp_payment_state_events(
    payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
    provider_verified_at,payload_sha256
  ) values (
    v_payment.id,p_provider_event_id,p_state,p_amount_kes,p_currency,
    p_provider_reference,p_provider_verified_at,p_payload_sha256
  ) returning id into v_event_id;

  if p_state='verified' then
    update public.kp_orders set payment_state='verified' where id=v_payment.order_id and payment_state='pending';
    for v_res in select * from public.kp_inventory_reservations
      where order_id=v_payment.order_id and state='held' for update
    loop
      update public.kp_inventory
      set quantity_on_hand=quantity_on_hand-v_res.quantity,
          quantity_reserved=quantity_reserved-v_res.quantity,updated_at=now()
      where product_id=v_res.product_id
        and quantity_on_hand >= v_res.quantity and quantity_reserved >= v_res.quantity;
      if not found then raise exception 'inventory reservation invariant failed' using errcode='23514'; end if;
      update public.kp_inventory_reservations
      set state='committed',committed_at=now() where id=v_res.id;
      insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
      values(v_res.product_id,'sale',-v_res.quantity,'order',v_payment.order_id,'Verified Paystack payment');
    end loop;
    for v_item in
      select oi.id,oi.creator_id,oi.unit_price_kes,oi.quantity,oi.commission_bps_snapshot
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_payment.order_id
    loop
      insert into public.kp_creator_ledger(
        creator_id,order_item_id,entry_type,amount_kes,eligibility_state,idempotency_key,metadata
      ) values (
        v_item.creator_id,v_item.id,'sale_pending',
        (v_item.unit_price_kes*v_item.quantity) -
          ((v_item.unit_price_kes*v_item.quantity*v_item.commission_bps_snapshot)/10000),
        'pending','sale:'||v_item.id::text,jsonb_build_object('payment_event_id',v_event_id)
      ) on conflict(idempotency_key) do nothing;
      insert into public.kp_ledger_state_events(ledger_entry_id,state,reason_code,reference_id)
      select id,'pending','payment_verified',v_event_id
      from public.kp_creator_ledger where idempotency_key='sale:'||v_item.id::text
      on conflict do nothing;
    end loop;
  elsif p_state in ('failed','refunded','disputed') then
    if p_state='failed' then
      update public.kp_orders set payment_state='failed' where id=v_payment.order_id and payment_state='pending';
      for v_res in select * from public.kp_inventory_reservations
        where order_id=v_payment.order_id and state='held' for update
      loop
        update public.kp_inventory set quantity_reserved=quantity_reserved-v_res.quantity,updated_at=now()
        where product_id=v_res.product_id and quantity_reserved>=v_res.quantity;
        update public.kp_inventory_reservations set state='released',released_at=now() where id=v_res.id;
        insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
        values(v_res.product_id,'release',-v_res.quantity,'order',v_payment.order_id,'Payment failed');
      end loop;
    else
      update public.kp_orders set payment_state=p_state where id=v_payment.order_id;
      insert into public.kp_ledger_state_events(ledger_entry_id,state,reason_code,reference_id)
      select l.id,'held',p_state,v_event_id
      from public.kp_creator_ledger l join public.kp_order_items oi on oi.id=l.order_item_id
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_payment.order_id;
    end if;
  end if;
  return jsonb_build_object('duplicate',false,'order_id',v_payment.order_id,'state',p_state);
end;
$$;

-- Browser roles cannot execute trusted checkout/payment functions. The Edge
-- Function uses the service role and performs Paystack verification before RPC.
revoke all on function private.kp_create_checkout(jsonb,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function private.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) from public,anon,authenticated;
grant execute on function private.kp_create_checkout(jsonb,uuid,text,text,text,text) to service_role;
grant execute on function private.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) to service_role;

commit;
