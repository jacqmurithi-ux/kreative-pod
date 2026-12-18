-- KREATIVE POD 2.0 — audited finance/operations reconciliation controls
-- Apply only in isolated development. No production project or legacy shop is modified.
begin;

alter table public.kp_payment_reconciliations
  add column if not exists reviewed_by uuid references auth.users(id),
  add column if not exists reviewed_at timestamptz,
  add column if not exists authorized_by uuid references auth.users(id),
  add column if not exists authorization_type text check (authorization_type in ('refund','fulfilment')),
  add column if not exists provider_refund_reference text;

create unique index if not exists kp_payment_reconciliations_refund_reference_uidx
  on public.kp_payment_reconciliations(provider_refund_reference)
  where provider_refund_reference is not null;

create table if not exists public.kp_payment_reconciliation_events (
  id uuid primary key default gen_random_uuid(),
  reconciliation_id uuid not null references public.kp_payment_reconciliations(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  actor_role text not null check (actor_role in ('operations','finance','support','superadmin')),
  action text not null check (action in ('review','authorize_refund','confirm_refund','authorize_fulfilment')),
  from_status text not null,
  to_status text not null,
  note text not null,
  provider_refund_reference text,
  created_at timestamptz not null default now()
);
create index if not exists kp_payment_reconciliation_events_case_idx
  on public.kp_payment_reconciliation_events(reconciliation_id, created_at);
alter table public.kp_payment_reconciliation_events enable row level security;
-- No direct table grants or browser policies: records are written/read through checked RPCs only.

create or replace function public.kp_reconciliation_event_immutable()
returns trigger language plpgsql
set search_path = pg_catalog, public
as $$
begin
  raise exception 'Payment reconciliation audit events are append-only';
end;
$$;
drop trigger if exists kp_payment_reconciliation_events_immutable on public.kp_payment_reconciliation_events;
create trigger kp_payment_reconciliation_events_immutable
before update or delete on public.kp_payment_reconciliation_events
for each row execute function public.kp_reconciliation_event_immutable();

create or replace function public.kp_list_payment_reconciliations(p_status text default null)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_role text;
  v_cases jsonb;
begin
  select admin_role into v_role
  from public.kp_marketplace_admins
  where user_id=auth.uid();
  if v_role is null or v_role not in ('finance','operations','superadmin') then raise exception 'Finance or operations administrator access required' using errcode='42501'; end if;
  if p_status is not null and p_status not in ('pending','under_review','refund_required','refund_initiated','refunded','fulfilment_authorized','fulfilled','closed') then
    raise exception 'Invalid reconciliation status';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id',r.id,'order_id',r.order_id,'provider_reference',r.provider_reference,
      'case_type',r.case_type,'status',r.status,'amount_kes',r.amount_kes,'currency',r.currency,
      'resolution_note',r.resolution_note,'reviewed_by',r.reviewed_by,'reviewed_at',r.reviewed_at,
      'authorized_by',r.authorized_by,'authorization_type',r.authorization_type,
      'provider_refund_reference',r.provider_refund_reference,
      'resolved_by',r.resolved_by,'resolved_at',r.resolved_at,
      'created_at',r.created_at,
      'events',coalesce((
        select jsonb_agg(jsonb_build_object(
          'actor_user_id',e.actor_user_id,'actor_role',e.actor_role,'action',e.action,
          'from_status',e.from_status,'to_status',e.to_status,'note',e.note,
          'provider_refund_reference',e.provider_refund_reference,'created_at',e.created_at
        ) order by e.created_at)
        from public.kp_payment_reconciliation_events e where e.reconciliation_id=r.id
      ),'[]'::jsonb)
    ) order by r.created_at
  ),'[]'::jsonb) into v_cases
  from public.kp_payment_reconciliations r
  where p_status is null or r.status=p_status;

  return jsonb_build_object('actor_role',v_role,'cases',v_cases);
end;
$$;

create or replace function public.kp_reconcile_payment_case(
  p_case_id uuid,
  p_action text,
  p_note text,
  p_provider_refund_reference text default null
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor uuid := auth.uid();
  v_role text;
  v_case public.kp_payment_reconciliations%rowtype;
  v_from text;
  v_to text;
  v_item record;
  v_stock record;
  v_expected integer := 0;
  v_updated integer := 0;
  v_refund_ref text;
begin
  if v_actor is null then raise exception 'Authentication required' using errcode='42501'; end if;
  select admin_role into v_role from public.kp_marketplace_admins where user_id=v_actor;
  if v_role is null then raise exception 'Marketplace administrator access required' using errcode='42501'; end if;
  if p_note is null or length(trim(p_note)) < 10 or length(trim(p_note)) > 1000 then
    raise exception 'A resolution note of 10 to 1000 characters is required';
  end if;
  if p_action is null or p_action not in ('review','authorize_refund','confirm_refund','authorize_fulfilment') then
    raise exception 'Unsupported reconciliation action';
  end if;

  select * into v_case from public.kp_payment_reconciliations where id=p_case_id for update;
  if not found then raise exception 'Reconciliation case not found'; end if;
  v_from := v_case.status;
  v_to := v_from;

  if p_action='review' then
    if v_role not in ('finance','operations','superadmin') then raise exception 'Finance or operations role required' using errcode='42501'; end if;
    if v_case.status <> 'pending' then raise exception 'Only pending cases can be taken for review'; end if;
    update public.kp_payment_reconciliations
      set status='under_review',reviewed_by=v_actor,reviewed_at=now(),
          resolution_note=trim(p_note),updated_at=now()
      where id=p_case_id;
    v_to := 'under_review';

  elsif p_action='authorize_refund' then
    if v_role not in ('finance','superadmin') then raise exception 'Finance role required to authorise refunds' using errcode='42501'; end if;
    if v_case.status <> 'under_review' then raise exception 'Case must be under review before refund authorisation'; end if;
    if v_case.reviewed_by=v_actor then raise exception 'Refund authorisation requires a different administrator from the reviewer'; end if;
    update public.kp_payment_reconciliations
      set status='refund_required',authorized_by=v_actor,authorization_type='refund',
          resolution_note=trim(p_note),updated_at=now()
      where id=p_case_id;
    v_to := 'refund_required';

  elsif p_action='confirm_refund' then
    if v_role not in ('finance','superadmin') then raise exception 'Finance role required to confirm refunds' using errcode='42501'; end if;
    if v_case.status <> 'refund_required' or v_case.authorization_type <> 'refund' then raise exception 'Refund must be separately authorised first'; end if;
    if v_case.authorized_by=v_actor then raise exception 'Refund confirmation requires a different administrator from the authoriser'; end if;
    v_refund_ref := nullif(trim(coalesce(p_provider_refund_reference,'')),'');
    if v_refund_ref is null or length(v_refund_ref)>200 then raise exception 'A valid Paystack refund reference is required'; end if;
    update public.kp_payment_attempts
      set status='reversed'
      where id=v_case.payment_attempt_id and status='late_succeeded';
    get diagnostics v_updated = row_count;
    if v_updated <> 1 then raise exception 'Late-success payment attempt is not eligible for refund confirmation'; end if;

    update public.kp_orders set status='refunded'
      where id=v_case.order_id and status='cancelled';
    get diagnostics v_updated = row_count;
    if v_updated <> 1 then raise exception 'Cancelled parent order is not eligible for refund confirmation'; end if;

    update public.kp_creator_orders set status='refunded'
      where order_id=v_case.order_id and status='cancelled';
    get diagnostics v_updated = row_count;
    if v_updated < 1 then raise exception 'No cancelled creator orders were available to mark refunded'; end if;

    update public.kp_payment_reconciliations
      set status='refunded',provider_refund_reference=v_refund_ref,
          resolution_note=trim(p_note),resolved_by=v_actor,resolved_at=now(),updated_at=now()
      where id=p_case_id;
    v_to := 'refunded';

  elsif p_action='authorize_fulfilment' then
    if v_role not in ('operations','superadmin') then raise exception 'Operations role required to authorise fulfilment' using errcode='42501'; end if;
    if v_case.status <> 'under_review' then raise exception 'Case must be under review before fulfilment authorisation'; end if;
    if v_case.reviewed_by=v_actor then raise exception 'Fulfilment authorisation requires a different administrator from the reviewer'; end if;
    if v_case.case_type not in ('late_success_after_expiry','late_success_after_cancellation','late_success_after_failure') then
      raise exception 'This case type is not eligible for late-payment fulfilment recovery';
    end if;

    perform 1 from public.kp_orders where id=v_case.order_id and status='cancelled' for update;
    if not found then raise exception 'Cancelled parent order was not found or has already changed state'; end if;
    if not exists(select 1 from public.kp_payment_attempts where id=v_case.payment_attempt_id and status='late_succeeded') then
      raise exception 'Payment is not verified as a late success';
    end if;

    -- Lock all affected variants in stable order and validate availability before consuming any stock.
    for v_item in
      select oi.variant_id,sum(oi.quantity)::integer as quantity
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_case.order_id
      group by oi.variant_id order by oi.variant_id
    loop
      select on_hand,reserved into v_stock
      from public.kp_variant_inventory where variant_id=v_item.variant_id for update;
      if not found then raise exception 'Inventory row missing for variant %; fulfilment not authorised',v_item.variant_id; end if;
      if v_stock.on_hand-v_stock.reserved < v_item.quantity then
        raise exception 'Insufficient available stock for variant %; fulfilment not authorised',v_item.variant_id;
      end if;
      v_expected := v_expected + 1;
    end loop;

    for v_item in
      select oi.variant_id,sum(oi.quantity)::integer as quantity
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_case.order_id
      group by oi.variant_id order by oi.variant_id
    loop
      update public.kp_variant_inventory
        set on_hand=on_hand-v_item.quantity,updated_at=now()
        where variant_id=v_item.variant_id and on_hand-reserved>=v_item.quantity;
      get diagnostics v_updated = row_count;
      if v_updated <> 1 then raise exception 'Inventory changed during fulfilment authorisation'; end if;
    end loop;

    update public.kp_orders set status='paid' where id=v_case.order_id and status='cancelled';
    update public.kp_creator_orders set status='paid' where order_id=v_case.order_id and status='cancelled';
    update public.kp_payment_reconciliations
      set status='fulfilment_authorized',authorized_by=v_actor,authorization_type='fulfilment',
          resolution_note=trim(p_note),resolved_by=v_actor,resolved_at=now(),updated_at=now()
      where id=p_case_id;
    v_to := 'fulfilment_authorized';
  end if;

  insert into public.kp_payment_reconciliation_events(
    reconciliation_id,actor_user_id,actor_role,action,from_status,to_status,note,provider_refund_reference
  ) values(p_case_id,v_actor,v_role,p_action,v_from,v_to,trim(p_note),case when p_action='confirm_refund' then v_refund_ref else null end);

  insert into public.kp_audit_events(actor_user_id,action,entity_type,entity_id,metadata)
  values(v_actor,'payment_reconciliation.'||p_action,'payment_reconciliation',p_case_id,
    jsonb_build_object('actor_role',v_role,'from_status',v_from,'to_status',v_to,
      'note',trim(p_note),'provider_refund_reference',case when p_action='confirm_refund' then v_refund_ref else null end));

  return jsonb_build_object('case_id',p_case_id,'action',p_action,'from_status',v_from,'to_status',v_to,'actor_role',v_role);
end;
$$;

revoke all on function public.kp_list_payment_reconciliations(text) from public,anon;
revoke all on function public.kp_reconcile_payment_case(uuid,text,text,text) from public,anon;
grant execute on function public.kp_list_payment_reconciliations(text) to authenticated;
grant execute on function public.kp_reconcile_payment_case(uuid,text,text,text) to authenticated;

commit;
