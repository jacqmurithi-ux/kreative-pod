-- KREATIVE POD marketplace transaction layer
-- Incremental against the December 2026 production creator/catalogue baseline.
-- Does not alter legacy shop tables, shop functions, or existing inventory columns.
begin;

create table public.kp_orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  customer_user_id uuid references auth.users(id) on delete restrict,
  guest_email text not null,
  currency text not null default 'KES' check(currency='KES'),
  subtotal_kes bigint not null check(subtotal_kes>=0),
  delivery_kes bigint not null default 0 check(delivery_kes>=0),
  total_kes bigint generated always as (subtotal_kes+delivery_kes) stored,
  status text not null default 'awaiting_payment'
    check(status in ('awaiting_payment','paid','processing','fulfilled','cancelled','refunded','disputed')),
  expires_at timestamptz not null default (now()+interval '20 minutes'),
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(char_length(btrim(guest_email)) between 3 and 320)
);

create table public.kp_creator_orders (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  status text not null default 'awaiting_payment'
    check(status in ('awaiting_payment','paid','in_production','ready','dispatched','collected','delivered','cancelled','returned','refunded')),
  production_completed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(order_id,creator_id),
  unique(id,creator_id)
);

create table public.kp_order_items (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  product_id uuid not null,
  variant_id uuid not null,
  product_title_snapshot text not null,
  variant_snapshot jsonb not null default '{}'::jsonb,
  quantity integer not null check(quantity between 1 and 100),
  unit_price_kes bigint not null check(unit_price_kes>=0),
  line_total_kes bigint generated always as (quantity::bigint*unit_price_kes) stored,
  foreign key (creator_order_id,creator_id) references public.kp_creator_orders(id,creator_id) on delete restrict,
  foreign key (variant_id,product_id,creator_id) references public.kp_product_variants(id,product_id,creator_id) on delete restrict
);

create table public.kp_payment_attempts (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  provider text not null default 'paystack' check(provider='paystack'),
  provider_reference text not null unique,
  amount_kes bigint not null check(amount_kes>0),
  status text not null default 'initiated'
    check(status in ('initiated','pending','succeeded','failed','abandoned','reversed')),
  verified_at timestamptz,
  provider_transaction_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.kp_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null default 'paystack' check(provider='paystack'),
  event_key text not null unique,
  event_type text not null,
  provider_reference text,
  payload_sha256 text not null,
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  processing_error_code text
);

create table public.kp_payment_reconciliations (
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.kp_orders(id) on delete restrict,
  payment_attempt_id uuid references public.kp_payment_attempts(id) on delete restrict,
  case_type text not null check(case_type in ('late_payment','amount_mismatch','duplicate_payment','refund_required','fulfilment_blocked','provider_reversal')),
  status text not null default 'open' check(status in ('open','under_review','refund_required','refund_confirmed','resolved','rejected')),
  amount_kes bigint not null check(amount_kes>=0),
  provider_reference text,
  details jsonb not null default '{}'::jsonb,
  opened_at timestamptz not null default now(),
  resolved_at timestamptz
);

create table public.kp_financial_ledger (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  creator_order_id uuid references public.kp_creator_orders(id) on delete restrict,
  entry_type text not null check(entry_type in ('creator_sale','commission','refund','adjustment','reversal')),
  amount_kes bigint not null check(amount_kes<>0),
  currency text not null default 'KES' check(currency='KES'),
  idempotency_key text not null unique,
  available_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.kp_expiry_scheduler_runs (
  id uuid primary key default gen_random_uuid(),
  run_key text not null unique,
  lease_token uuid not null,
  status text not null check(status in ('running','succeeded','failed')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  expired_count integer not null default 0,
  error_code text
);

create table public.kp_ops_alert_outbox (
  id uuid primary key default gen_random_uuid(),
  dedupe_key text not null unique,
  event text not null,
  severity text not null check(severity in ('low','medium','high','critical')),
  environment text not null,
  summary text not null,
  attributes jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check(status in ('pending','leased','delivered','dead')),
  attempt_count integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  lease_token uuid,
  lease_until timestamptz,
  last_error_code text,
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index kp_orders_expiry_idx on public.kp_orders(expires_at) where status='awaiting_payment';
create index kp_creator_orders_creator_status_idx on public.kp_creator_orders(creator_id,status,created_at desc);
create index kp_order_items_variant_idx on public.kp_order_items(variant_id);
create index kp_payment_reconciliation_status_idx on public.kp_payment_reconciliations(status,opened_at);
create index kp_ops_alert_pending_idx on public.kp_ops_alert_outbox(status,next_attempt_at,created_at);

alter table public.kp_orders enable row level security;
alter table public.kp_creator_orders enable row level security;
alter table public.kp_order_items enable row level security;
alter table public.kp_payment_attempts enable row level security;
alter table public.kp_webhook_events enable row level security;
alter table public.kp_payment_reconciliations enable row level security;
alter table public.kp_financial_ledger enable row level security;
alter table public.kp_expiry_scheduler_runs enable row level security;
alter table public.kp_ops_alert_outbox enable row level security;

create policy kp_orders_customer_read on public.kp_orders for select to authenticated using(customer_user_id=(select auth.uid()));
create policy kp_creator_orders_member_read on public.kp_creator_orders for select to authenticated using(private.kp_is_creator_member(creator_id) or exists(select 1 from public.kp_orders o where o.id=order_id and o.customer_user_id=(select auth.uid())));
create policy kp_order_items_member_read on public.kp_order_items for select to authenticated using(exists(select 1 from public.kp_creator_orders co join public.kp_orders o on o.id=co.order_id where co.id=creator_order_id and (private.kp_is_creator_member(co.creator_id) or o.customer_user_id=(select auth.uid()))));
create policy kp_ledger_creator_read on public.kp_financial_ledger for select to authenticated using(private.kp_is_creator_member(creator_id) or (select private.kp_is_marketplace_admin()));
create policy kp_reconciliation_admin_read on public.kp_payment_reconciliations for select to authenticated using((select private.kp_is_marketplace_admin()));

revoke all on public.kp_payment_attempts,public.kp_webhook_events,public.kp_expiry_scheduler_runs,public.kp_ops_alert_outbox from anon,authenticated;
revoke all on public.kp_payment_reconciliations from anon,authenticated;
revoke all on public.kp_financial_ledger from anon,authenticated;
grant select on public.kp_orders,public.kp_creator_orders,public.kp_order_items to authenticated;
grant select on public.kp_financial_ledger,public.kp_payment_reconciliations to authenticated;
grant all on public.kp_orders,public.kp_creator_orders,public.kp_order_items,public.kp_payment_attempts,public.kp_webhook_events,public.kp_payment_reconciliations,public.kp_financial_ledger,public.kp_expiry_scheduler_runs,public.kp_ops_alert_outbox to service_role;

-- Checkout is a service-only transaction. Lock variants and inventory in UUID order
-- to prevent deadlocks; calculate all prices on the server from published catalogue rows.
create or replace function public.kp_create_checkout(p_items jsonb,p_email text,p_customer_user_id uuid default null,p_delivery_kes integer default 0)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_order uuid:=gen_random_uuid(); v_number text:='KP-'||to_char(clock_timestamp(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 v_ref text:='KP'||replace(gen_random_uuid()::text,'-',''); v_email text:=lower(btrim(p_email));
 v_subtotal bigint:=0; v_item jsonb; v_variant uuid; v_qty integer; v_creator uuid; v_product uuid;
 v_price bigint; v_title text; v_snapshot jsonb; v_available integer; v_creator_order uuid;
begin
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items) not between 1 and 20 then raise exception 'cart must contain 1 to 20 items' using errcode='22023'; end if;
 if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'valid customer email required' using errcode='22023'; end if;
 if p_delivery_kes is null or p_delivery_kes<0 or p_delivery_kes>100000 then raise exception 'invalid delivery fee' using errcode='22023'; end if;
 for v_item in select value from jsonb_array_elements(p_items) order by (value->>'variant_id')::uuid loop
   v_variant:=(v_item->>'variant_id')::uuid; v_qty:=(v_item->>'quantity')::integer;
   if v_qty not between 1 and 20 then raise exception 'invalid item quantity' using errcode='22023'; end if;
   if exists(select 1 from jsonb_array_elements(p_items) as x(value) where x.value->>'variant_id'=v_variant::text group by x.value->>'variant_id' having count(*)>1) then raise exception 'duplicate variant lines are not allowed' using errcode='22023'; end if;
   select v.product_id,v.creator_id,coalesce(v.price_override_kes,p.price_kes),p.title,
          jsonb_build_object('size',v.size_label,'color',v.color_label,'attributes',v.attributes)
     into v_product,v_creator,v_price,v_title,v_snapshot
     from public.kp_product_variants v join public.kp_products p on p.id=v.product_id and p.creator_id=v.creator_id
     join public.kp_creators c on c.id=v.creator_id
    where v.id=v_variant and p.status='published' and c.status='active'
    for update of v,p;
   if not found then raise exception 'product or variant unavailable' using errcode='P0002'; end if;
   if v_price<0 then raise exception 'invalid server product price' using errcode='22023'; end if;
   select quantity_on_hand-quantity_reserved into v_available from public.kp_variant_inventory where variant_id=v_variant for update;
   if not found or v_available<v_qty then raise exception 'insufficient available stock' using errcode='23514'; end if;
   update public.kp_variant_inventory set quantity_reserved=quantity_reserved+v_qty,updated_at=now() where variant_id=v_variant;
   insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,reference_type,reference_id,reason)
   values(v_variant,'reserve',v_qty,'marketplace_order',v_order,'checkout stock reservation');
   v_subtotal:=v_subtotal+(v_price::bigint*v_qty);
 end loop;
 insert into public.kp_orders(id,order_number,customer_user_id,guest_email,subtotal_kes,delivery_kes)
 values(v_order,v_number,p_customer_user_id,v_email,v_subtotal,p_delivery_kes);
 for v_item in select value from jsonb_array_elements(p_items) loop
   v_variant:=(v_item->>'variant_id')::uuid; v_qty:=(v_item->>'quantity')::integer;
   select v.product_id,v.creator_id,coalesce(v.price_override_kes,p.price_kes),p.title,
          jsonb_build_object('size',v.size_label,'color',v.color_label,'attributes',v.attributes)
     into v_product,v_creator,v_price,v_title,v_snapshot
     from public.kp_product_variants v join public.kp_products p on p.id=v.product_id and p.creator_id=v.creator_id where v.id=v_variant;
   select id into v_creator_order from public.kp_creator_orders where order_id=v_order and creator_id=v_creator;
   if not found then
     v_creator_order:=gen_random_uuid();
     insert into public.kp_creator_orders(id,order_id,creator_id) values(v_creator_order,v_order,v_creator);
   end if;
   insert into public.kp_order_items(creator_order_id,creator_id,product_id,variant_id,product_title_snapshot,variant_snapshot,quantity,unit_price_kes)
   values(v_creator_order,v_creator,v_product,v_variant,v_title,coalesce(v_snapshot,'{}'::jsonb),v_qty,v_price);
 end loop;
 insert into public.kp_payment_attempts(order_id,provider_reference,amount_kes,status)
 values(v_order,v_ref,v_subtotal+p_delivery_kes,'initiated');
 return jsonb_build_object('order_id',v_order,'order_number',v_number,'reference',v_ref,'email',v_email,'amount_kes',v_subtotal+p_delivery_kes);
exception when others then
 -- Any exception rolls back the order and every reservation in this transaction.
 raise;
end $$;

create or replace function public.kp_cancel_unpaid_checkout(p_reference text)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_order uuid; v_status text; r record;
begin
 select order_id into v_order from public.kp_payment_attempts where provider_reference=p_reference;
 if not found then return false; end if;
 select status into v_status from public.kp_orders where id=v_order for update;
 if not found then return false; end if;
 perform 1 from public.kp_payment_attempts where provider_reference=p_reference and order_id=v_order for update;
 if v_status<>'awaiting_payment' then return false; end if;
 for r in select oi.variant_id,sum(oi.quantity)::integer qty from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id where co.order_id=v_order group by oi.variant_id order by oi.variant_id loop
  update public.kp_variant_inventory set quantity_reserved=quantity_reserved-r.qty,updated_at=now() where variant_id=r.variant_id and quantity_reserved>=r.qty;
  if not found then raise exception 'reservation ledger mismatch for variant %',r.variant_id; end if;
  insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,reference_type,reference_id,reason)
  values(r.variant_id,'release',-r.qty,'marketplace_order',v_order,'unpaid checkout cancelled');
 end loop;
 update public.kp_orders set status='cancelled',updated_at=now() where id=v_order;
 update public.kp_payment_attempts set status='abandoned',updated_at=now() where order_id=v_order and status in ('initiated','pending');
 return true;
end $$;

create or replace function public.kp_finalize_paystack_payment(p_reference text,p_amount_minor bigint,p_currency text,p_provider_transaction_id text,p_payload_sha256 text)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_attempt public.kp_payment_attempts%rowtype; v_order public.kp_orders%rowtype; v_order_id uuid; r record;
begin
 select order_id into v_order_id from public.kp_payment_attempts where provider_reference=p_reference;
 if not found then raise exception 'payment attempt not found' using errcode='P0002'; end if;
 select * into v_order from public.kp_orders where id=v_order_id for update;
 if not found then raise exception 'order not found' using errcode='P0002'; end if;
 select * into v_attempt from public.kp_payment_attempts where provider_reference=p_reference and order_id=v_order_id for update;
 if p_currency<>'KES' or p_amount_minor<>v_attempt.amount_kes*100 then
  insert into public.kp_payment_reconciliations(order_id,payment_attempt_id,case_type,status,amount_kes,provider_reference,details)
  values(v_order.id,v_attempt.id,'amount_mismatch','open',v_attempt.amount_kes,p_reference,jsonb_build_object('provider_amount_minor',p_amount_minor,'currency',p_currency));
  return false;
 end if;
 if v_attempt.status='succeeded' and v_order.status='paid' then return true; end if;
 if v_order.status<>'awaiting_payment' then
  insert into public.kp_payment_reconciliations(order_id,payment_attempt_id,case_type,status,amount_kes,provider_reference,details)
  values(v_order.id,v_attempt.id,'late_payment','open',v_attempt.amount_kes,p_reference,jsonb_build_object('order_status',v_order.status));
  return false;
 end if;
 if exists(
   select 1 from (select oi.variant_id,sum(oi.quantity)::integer qty from public.kp_order_items oi
     join public.kp_creator_orders co on co.id=oi.creator_order_id where co.order_id=v_order.id group by oi.variant_id) x
   left join public.kp_variant_inventory i on i.variant_id=x.variant_id
   where i.variant_id is null or i.quantity_reserved<x.qty or i.quantity_on_hand<x.qty
 ) then
   insert into public.kp_payment_reconciliations(order_id,payment_attempt_id,case_type,status,amount_kes,provider_reference,details)
   values(v_order.id,v_attempt.id,'fulfilment_blocked','open',v_attempt.amount_kes,p_reference,'{"reason":"reservation_mismatch"}'::jsonb);
   perform public.kp_enqueue_ops_alert('fulfilment_blocked:'||v_order.id::text,'fulfilment_blocked','high','production',
     'Verified payment requires inventory reconciliation; automatic fulfilment was blocked.',
     jsonb_build_object('order_id',v_order.id,'payment_reference',p_reference));
   return false;
 end if;
 for r in select oi.variant_id,sum(oi.quantity)::integer qty from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id where co.order_id=v_order.id group by oi.variant_id order by oi.variant_id loop
  update public.kp_variant_inventory set quantity_reserved=quantity_reserved-r.qty,quantity_on_hand=quantity_on_hand-r.qty,updated_at=now()
   where variant_id=r.variant_id;
  insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,reference_type,reference_id,reason)
  values(r.variant_id,'sale',-r.qty,'marketplace_order',v_order.id,'verified Paystack payment');
 end loop;
 update public.kp_orders set status='paid',paid_at=now(),updated_at=now() where id=v_order.id;
 update public.kp_creator_orders set status='paid' where order_id=v_order.id;
 update public.kp_payment_attempts set status='succeeded',verified_at=now(),provider_transaction_id=p_provider_transaction_id,updated_at=now() where id=v_attempt.id;
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details)
 values(null,'marketplace_payment_verified','marketplace_order',v_order.id,jsonb_build_object('reference',p_reference,'amount_kes',v_attempt.amount_kes,'payload_sha256',p_payload_sha256));
 return true;
end $$;


create or replace function public.kp_process_paystack_webhook(
 p_event_key text,p_event_type text,p_reference text,p_amount_minor bigint,p_currency text,
 p_provider_transaction_id text,p_payload_sha256 text
) returns boolean language plpgsql security definer set search_path='' as $$
declare e public.kp_webhook_events%rowtype; ok boolean;
begin
 insert into public.kp_webhook_events(event_key,event_type,provider_reference,payload_sha256)
 values(left(p_event_key,180),left(p_event_type,80),p_reference,p_payload_sha256)
 on conflict(event_key) do nothing;
 select * into e from public.kp_webhook_events where event_key=left(p_event_key,180) for update;
 if e.processed_at is not null then return true; end if;
 ok:=public.kp_finalize_paystack_payment(p_reference,p_amount_minor,p_currency,p_provider_transaction_id,p_payload_sha256);
 update public.kp_webhook_events set processed_at=now(),
  processing_error_code=case when ok then null else 'payment_reconciliation_required' end where id=e.id;
 return ok;
end $$;
revoke all on function public.kp_process_paystack_webhook(text,text,text,bigint,text,text,text) from public,anon,authenticated;
grant execute on function public.kp_process_paystack_webhook(text,text,text,bigint,text,text,text) to service_role;

create or replace function public.kp_expire_unpaid_checkouts(p_limit integer default 100)
returns integer language plpgsql security definer set search_path='' as $$
declare v_count integer:=0; o record; r record;
begin
 if p_limit not between 1 and 500 then raise exception 'invalid expiry batch size'; end if;
 for o in select id from public.kp_orders where status='awaiting_payment' and expires_at<=now() order by expires_at for update skip locked limit p_limit loop
  for r in select oi.variant_id,sum(oi.quantity)::integer qty from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id where co.order_id=o.id group by oi.variant_id order by oi.variant_id loop
   update public.kp_variant_inventory set quantity_reserved=quantity_reserved-r.qty,updated_at=now() where variant_id=r.variant_id and quantity_reserved>=r.qty;
   if not found then raise exception 'expiry reservation mismatch for variant %',r.variant_id; end if;
   insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,reference_type,reference_id,reason)
   values(r.variant_id,'release',-r.qty,'marketplace_order',o.id,'checkout expired');
  end loop;
  update public.kp_orders set status='cancelled',updated_at=now() where id=o.id;
  update public.kp_payment_attempts set status='abandoned',updated_at=now() where order_id=o.id and status in ('initiated','pending');
  v_count:=v_count+1;
 end loop;
 return v_count;
end $$;

create or replace function public.kp_enqueue_ops_alert(p_dedupe_key text,p_event text,p_severity text,p_environment text,p_summary text,p_attributes jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 insert into public.kp_ops_alert_outbox(dedupe_key,event,severity,environment,summary,attributes)
 values(left(p_dedupe_key,180),left(p_event,80),p_severity,left(p_environment,40),left(p_summary,500),coalesce(p_attributes,'{}'::jsonb))
 on conflict(dedupe_key) do update set dedupe_key=excluded.dedupe_key
 returning id into v_id;
 return v_id;
end $$;

create or replace function public.kp_ops_alert_claim(p_lease_seconds integer default 30)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.kp_ops_alert_outbox%rowtype; t uuid:=gen_random_uuid();
begin
 if p_lease_seconds not between 5 and 300 then raise exception 'invalid lease'; end if;
 select * into a from public.kp_ops_alert_outbox where (status='pending' and next_attempt_at<=now()) or (status='leased' and lease_until<=now()) order by next_attempt_at,created_at limit 1 for update skip locked;
 if not found then return null; end if;
 update public.kp_ops_alert_outbox set status='leased',lease_token=t,lease_until=now()+make_interval(secs=>p_lease_seconds),attempt_count=attempt_count+1,updated_at=now() where id=a.id returning * into a;
 return to_jsonb(a);
end $$;

create or replace function public.kp_ops_alert_complete(p_id uuid,p_token uuid)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 update public.kp_ops_alert_outbox set status='delivered',delivered_at=now(),lease_token=null,lease_until=null,updated_at=now() where id=p_id and status='leased' and lease_token=p_token;
 return found;
end $$;

create or replace function public.kp_ops_alert_retry(p_id uuid,p_token uuid,p_error_code text default 'receiver_unavailable')
returns boolean language plpgsql security definer set search_path='' as $$
declare n integer;
begin
 select attempt_count into n from public.kp_ops_alert_outbox where id=p_id and status='leased' and lease_token=p_token for update;
 if not found then return false; end if;
 update public.kp_ops_alert_outbox set status=case when n>=8 then 'dead' else 'pending' end,
 next_attempt_at=now()+least(interval '1 minute'*power(2::numeric,least(n-1,5)),interval '30 minutes'),
 last_error_code=left(coalesce(p_error_code,'receiver_unavailable'),40),lease_token=null,lease_until=null,updated_at=now() where id=p_id;
 return true;
end $$;


create or replace function public.kp_expiry_check_health(p_stale_minutes integer default 20,p_environment text default 'UNLABELLED')
returns jsonb language plpgsql security definer set search_path='' as $$
declare last_ok timestamptz; last_activity timestamptz; backlog integer; oldest timestamptz;
begin
 if p_stale_minutes not between 5 and 1440 then raise exception 'invalid stale threshold'; end if;
 select max(finished_at) into last_ok from public.kp_expiry_scheduler_runs where status='succeeded';
 select max(started_at) into last_activity from public.kp_expiry_scheduler_runs;
 select count(*),min(expires_at) into backlog,oldest from public.kp_orders where status='awaiting_payment' and expires_at<=now();
 if last_ok is null or last_ok<now()-make_interval(mins=>p_stale_minutes) then
  perform public.kp_enqueue_ops_alert('expiry_scheduler_missed:'||to_char(now(),'YYYYMMDDHH24'),
   'expiry_scheduler_missed','critical',left(p_environment,40),
   'Marketplace checkout expiry scheduler has no recent successful run.',
   jsonb_build_object('last_success_at',last_ok,'last_activity_at',last_activity,'threshold_minutes',p_stale_minutes));
 end if;
 if backlog>0 and oldest<now()-interval '30 minutes' then
  perform public.kp_enqueue_ops_alert('expiry_backlog:'||to_char(now(),'YYYYMMDDHH24'),
   'expiry_backlog','high',left(p_environment,40),
   'Expired unpaid checkouts are accumulating beyond the recovery window.',
   jsonb_build_object('backlog_count',backlog,'oldest_expired_at',oldest));
 end if;
 return jsonb_build_object('last_success_at',last_ok,'last_activity_at',last_activity,'backlog_count',backlog,'oldest_expired_at',oldest);
end $$;
revoke all on function public.kp_expiry_check_health(integer,text) from public,anon,authenticated;
grant execute on function public.kp_expiry_check_health(integer,text) to service_role;

create or replace function public.kp_expiry_scheduler_begin(p_run_key text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare t uuid:=gen_random_uuid(); r public.kp_expiry_scheduler_runs%rowtype;
begin
 insert into public.kp_expiry_scheduler_runs(run_key,lease_token,status) values(p_run_key,t,'running')
 on conflict(run_key) do update set lease_token=t,status='running',started_at=now(),finished_at=null,error_code=null
 where public.kp_expiry_scheduler_runs.status<>'running' or public.kp_expiry_scheduler_runs.started_at<now()-interval '10 minutes'
 returning * into r;
 if not found then return null; end if;
 return jsonb_build_object('id',r.id,'lease_token',r.lease_token);
end $$;

create or replace function public.kp_expiry_scheduler_finish(p_id uuid,p_token uuid,p_ok boolean,p_expired integer,p_error_code text default null)
returns boolean language plpgsql security definer set search_path='' as $$
begin
 update public.kp_expiry_scheduler_runs set status=case when p_ok then 'succeeded' else 'failed' end,finished_at=now(),expired_count=greatest(p_expired,0),error_code=left(p_error_code,80)
 where id=p_id and lease_token=p_token and status='running';
 return found;
end $$;


-- Admin reconciliation actions are bound to the existing private admin registry.
-- Refund authorization and confirmation must be performed by different active admins.
create or replace function public.kp_reconcile_payment_case(p_case_id uuid,p_action text,p_note text,p_provider_refund_reference text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.kp_payment_reconciliations%rowtype; actor uuid:=auth.uid(); d jsonb;
begin
 if actor is null or not private.kp_is_marketplace_admin() then raise exception 'marketplace administrator access required' using errcode='42501'; end if;
 if p_note is null or char_length(btrim(p_note))<4 or char_length(p_note)>1000 then raise exception 'a note of 4 to 1000 characters is required' using errcode='22023'; end if;
 select * into c from public.kp_payment_reconciliations where id=p_case_id for update;
 if not found then raise exception 'reconciliation case not found' using errcode='P0002'; end if;
 d:=coalesce(c.details,'{}'::jsonb)||jsonb_build_object('last_action',p_action,'last_actor',actor,'last_note',btrim(p_note),'updated_at',now());
 if p_action='review' and c.status='open' then
   update public.kp_payment_reconciliations set status='under_review',details=d where id=c.id;
 elsif p_action='authorize_refund' and c.status in ('open','under_review') then
   update public.kp_payment_reconciliations set status='refund_required',details=d||jsonb_build_object('refund_authorized_by',actor) where id=c.id;
 elsif p_action='confirm_refund' and c.status='refund_required' then
   if c.details->>'refund_authorized_by'=actor::text then raise exception 'refund confirmation requires a different administrator' using errcode='42501'; end if;
   if p_provider_refund_reference is null or char_length(btrim(p_provider_refund_reference))<4 or char_length(p_provider_refund_reference)>160 then raise exception 'provider refund reference required' using errcode='22023'; end if;
   update public.kp_payment_reconciliations set status='refund_confirmed',resolved_at=now(),
     details=d||jsonb_build_object('refund_confirmed_by',actor,'provider_refund_reference',btrim(p_provider_refund_reference)) where id=c.id;
 elsif p_action='resolve' and c.status in ('under_review','refund_confirmed') then
   update public.kp_payment_reconciliations set status='resolved',resolved_at=now(),details=d where id=c.id;
 else
   raise exception 'invalid reconciliation state transition' using errcode='22023';
 end if;
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details)
 values(actor,'payment_reconciliation_'||p_action,'payment_reconciliation',c.id,jsonb_build_object('note',btrim(p_note),'provider_refund_reference',p_provider_refund_reference));
 return jsonb_build_object('case_id',c.id,'action',p_action);
end $$;


create or replace function public.kp_list_payment_reconciliations(p_status text default null)
returns setof public.kp_payment_reconciliations
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or not private.kp_is_marketplace_admin() then
  raise exception 'marketplace administrator access required' using errcode='42501';
 end if;
 return query select * from public.kp_payment_reconciliations
  where p_status is null or status=p_status order by opened_at desc limit 250;
end $$;
revoke all on function public.kp_list_payment_reconciliations(text) from public,anon;
grant execute on function public.kp_list_payment_reconciliations(text) to authenticated,service_role;

create or replace function public.kp_reconciliation_alert_after_insert()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='open' then
  perform public.kp_enqueue_ops_alert('payment_reconciliation:'||new.id::text,'payment_reconciliation_open','high','production',
    'A marketplace payment requires manual reconciliation.',
    jsonb_build_object('case_id',new.id,'case_type',new.case_type,'amount_kes',new.amount_kes));
 end if;
 return new;
end $$;

create or replace function public.kp_reconciliation_alert_after_update()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='refund_required' and old.status is distinct from new.status then
  perform public.kp_enqueue_ops_alert('refund_required:'||new.id::text,'refund_awaiting_confirmation','high','production',
    'A refund is authorized and awaiting manual provider execution and independent confirmation.',
    jsonb_build_object('case_id',new.id,'amount_kes',new.amount_kes));
 end if;
 return new;
end $$;

create trigger kp_payment_reconciliation_alert_insert after insert on public.kp_payment_reconciliations
for each row execute function public.kp_reconciliation_alert_after_insert();
create trigger kp_payment_reconciliation_alert_update after update of status on public.kp_payment_reconciliations
for each row execute function public.kp_reconciliation_alert_after_update();

revoke all on function public.kp_reconcile_payment_case(uuid,text,text,text) from public,anon;
grant execute on function public.kp_reconcile_payment_case(uuid,text,text,text) to authenticated,service_role;
revoke all on function public.kp_reconciliation_alert_after_insert() from public,anon,authenticated;
revoke all on function public.kp_reconciliation_alert_after_update() from public,anon,authenticated;

-- Service-only execution; no client role can reserve stock, confirm money or claim jobs.
revoke all on function public.kp_reconcile_payment_case(uuid,text,text,text) from public,anon;
revoke all on function public.kp_create_checkout(jsonb,text,uuid,integer) from public,anon,authenticated;
revoke all on function public.kp_cancel_unpaid_checkout(text) from public,anon,authenticated;
revoke all on function public.kp_finalize_paystack_payment(text,bigint,text,text,text) from public,anon,authenticated;
revoke all on function public.kp_process_paystack_webhook(text,text,text,bigint,text,text,text) from public,anon,authenticated;
revoke all on function public.kp_expire_unpaid_checkouts(integer) from public,anon,authenticated;
revoke all on function public.kp_enqueue_ops_alert(text,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_claim(integer) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_complete(uuid,uuid) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_retry(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.kp_expiry_check_health(integer,text) from public,anon,authenticated;
revoke all on function public.kp_expiry_scheduler_begin(text) from public,anon,authenticated;
revoke all on function public.kp_expiry_scheduler_finish(uuid,uuid,boolean,integer,text) from public,anon,authenticated;
grant execute on function public.kp_create_checkout(jsonb,text,uuid,integer) to service_role;
grant execute on function public.kp_cancel_unpaid_checkout(text) to service_role;
grant execute on function public.kp_finalize_paystack_payment(text,bigint,text,text,text) to service_role;
grant execute on function public.kp_process_paystack_webhook(text,text,text,bigint,text,text,text) to service_role;
grant execute on function public.kp_expire_unpaid_checkouts(integer) to service_role;
grant execute on function public.kp_enqueue_ops_alert(text,text,text,text,text,jsonb) to service_role;
grant execute on function public.kp_ops_alert_claim(integer) to service_role;
grant execute on function public.kp_ops_alert_complete(uuid,uuid) to service_role;
grant execute on function public.kp_ops_alert_retry(uuid,uuid,text) to service_role;
grant execute on function public.kp_expiry_check_health(integer,text) to service_role;
grant execute on function public.kp_expiry_scheduler_begin(text) to service_role;
grant execute on function public.kp_expiry_scheduler_finish(uuid,uuid,boolean,integer,text) to service_role;

commit;
