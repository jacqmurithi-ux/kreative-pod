-- KREATIVE POD 2.0 — payment expiry and late-success reconciliation
-- Apply only to an isolated development database after review.
begin;

alter table public.kp_payment_attempts
  add column if not exists expires_at timestamptz not null default (now() + interval '15 minutes');

alter table public.kp_payment_attempts
  drop constraint if exists kp_payment_attempts_status_check;
alter table public.kp_payment_attempts
  add constraint kp_payment_attempts_status_check
  check (status in ('initiated','pending','succeeded','failed','abandoned','reversed','expired','late_succeeded'));

create index if not exists kp_payment_attempts_expiry_idx
  on public.kp_payment_attempts(expires_at, id)
  where status in ('initiated','pending');

create table if not exists public.kp_payment_reconciliations (
  id uuid primary key default gen_random_uuid(),
  payment_attempt_id uuid not null unique references public.kp_payment_attempts(id) on delete restrict,
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  provider_reference text not null unique,
  case_type text not null check (case_type in ('late_success_after_expiry','late_success_after_cancellation','late_success_after_failure')),
  status text not null default 'pending' check (status in ('pending','under_review','refund_required','refund_initiated','refunded','fulfilment_authorized','fulfilled','closed')),
  amount_kes integer not null check (amount_kes > 0),
  currency text not null check (currency='KES'),
  provider_payload jsonb not null default '{}'::jsonb,
  resolution_note text,
  resolved_by uuid references auth.users(id),
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.kp_payment_reconciliations enable row level security;
create index if not exists kp_payment_reconciliations_status_idx
  on public.kp_payment_reconciliations(status, created_at);

-- Service-role-only expiry worker. SKIP LOCKED permits multiple workers safely.
create or replace function public.kp_expire_unpaid_checkouts(p_limit integer default 100)
returns integer
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_attempt record;
  v_expected integer;
  v_updated integer;
  v_count integer := 0;
begin
  if p_limit is null or p_limit < 1 or p_limit > 1000 then
    raise exception 'Expiry batch limit must be between 1 and 1000';
  end if;

  for v_attempt in
    select id, order_id, provider_reference
    from public.kp_payment_attempts
    where status in ('initiated','pending') and expires_at <= now()
    order by expires_at, id
    limit p_limit
    for update skip locked
  loop
    update public.kp_payment_attempts
      set status='expired'
      where id=v_attempt.id and status in ('initiated','pending');

    update public.kp_orders
      set status='cancelled'
      where id=v_attempt.order_id and status='awaiting_payment';
    update public.kp_creator_orders
      set status='cancelled'
      where order_id=v_attempt.order_id and status='awaiting_payment';

    with quantities as (
      select oi.variant_id, sum(oi.quantity)::integer as quantity
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_attempt.order_id
      group by oi.variant_id
    )
    select count(*) into v_expected from quantities;

    with quantities as (
      select oi.variant_id, sum(oi.quantity)::integer as quantity
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_attempt.order_id
      group by oi.variant_id
    )
    update public.kp_variant_inventory i
      set reserved=i.reserved-q.quantity, updated_at=now()
      from quantities q
      where i.variant_id=q.variant_id and i.reserved>=q.quantity;
    get diagnostics v_updated = row_count;
    if v_updated <> v_expected then
      raise exception 'Reservation mismatch while expiring payment reference %', v_attempt.provider_reference;
    end if;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- A verified success arriving after reservation release is recorded, never silently
-- marked paid or fulfilled. It enters a manual refund/fulfilment reconciliation queue.
create or replace function public.kp_finalize_paystack_payment(p_reference text,p_payload jsonb)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_attempt public.kp_payment_attempts%rowtype;
  v_expected integer;
  v_updated integer;
  v_case_type text;
begin
  select * into v_attempt
  from public.kp_payment_attempts
  where provider_reference=p_reference
  for update;
  if not found then return false; end if;
  if v_attempt.status='succeeded' or v_attempt.status='late_succeeded' then
    return true;
  end if;

  if v_attempt.status in ('expired','abandoned','failed') then
    v_case_type := case v_attempt.status
      when 'expired' then 'late_success_after_expiry'
      when 'abandoned' then 'late_success_after_cancellation'
      else 'late_success_after_failure'
    end;
    update public.kp_payment_attempts
      set status='late_succeeded', verified_at=now()
      where id=v_attempt.id;

    insert into public.kp_payment_reconciliations(
      payment_attempt_id,order_id,provider_reference,case_type,
      amount_kes,currency,provider_payload
    ) values (
      v_attempt.id,v_attempt.order_id,p_reference,v_case_type,
      v_attempt.amount_kes,'KES',coalesce(p_payload,'{}'::jsonb)
    ) on conflict(payment_attempt_id) do nothing;

    insert into public.kp_webhook_events(event_key,event_type,payload,processed_at)
    values('paystack-late:'||p_reference,'charge.success.late',coalesce(p_payload,'{}'::jsonb),now())
    on conflict(event_key) do nothing;
    return true;
  end if;

  if v_attempt.status not in ('initiated','pending') then return false; end if;

  update public.kp_payment_attempts
    set status='succeeded',verified_at=now()
    where id=v_attempt.id;
  update public.kp_orders
    set status='paid'
    where id=v_attempt.order_id and status='awaiting_payment';
  update public.kp_creator_orders
    set status='paid'
    where order_id=v_attempt.order_id and status='awaiting_payment';

  select count(distinct oi.variant_id) into v_expected
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id;
  update public.kp_variant_inventory i
    set on_hand=i.on_hand-oi.quantity,reserved=i.reserved-oi.quantity,updated_at=now()
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id and i.variant_id=oi.variant_id
    and i.reserved>=oi.quantity and i.on_hand>=oi.quantity;
  get diagnostics v_updated = row_count;
  if v_updated <> v_expected then
    raise exception 'Reserved inventory mismatch while finalizing paid order';
  end if;

  insert into public.kp_webhook_events(event_key,event_type,payload,processed_at)
  values('paystack:'||p_reference,'charge.success',coalesce(p_payload,'{}'::jsonb),now())
  on conflict(event_key) do update
    set processed_at=excluded.processed_at,payload=excluded.payload;
  return true;
end;
$$;

revoke all on function public.kp_expire_unpaid_checkouts(integer) from public,anon,authenticated;
grant execute on function public.kp_expire_unpaid_checkouts(integer) to service_role;
revoke all on function public.kp_finalize_paystack_payment(text,jsonb) from public,anon,authenticated;
grant execute on function public.kp_finalize_paystack_payment(text,jsonb) to service_role;

commit;
