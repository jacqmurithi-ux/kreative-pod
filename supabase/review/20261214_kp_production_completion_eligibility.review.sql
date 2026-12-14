-- KREATIVE POD — PRODUCTION COMPLETION RELEASES PAID CREATOR EARNINGS
-- Review only. Apply after the foundation, onboarding addendum and operations kernel.
-- Policy: verified payment + production marked complete + no active refund/dispute
-- or reconciliation hold makes the creator's sale earnings payout-eligible.
-- Customer delivery/collection is NOT a cashout prerequisite.
begin;

alter table public.kp_fulfilment_events
  drop constraint if exists kp_fulfilment_events_event_type_check;
alter table public.kp_fulfilment_events
  add constraint kp_fulfilment_events_event_type_check
  check (event_type in (
    'processing','production_completed','ready','dispatched',
    'delivery_confirmed','collection_confirmed','failed_delivery',
    'returned','cancelled'
  ));

create or replace function private.kp_mark_production_complete(
  p_creator_order_id uuid,
  p_actor_user_id uuid,
  p_reason text,
  p_evidence_reference text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_creator_order public.kp_creator_orders%rowtype;
  v_order public.kp_orders%rowtype;
  v_event_id uuid;
  v_ledger_count integer := 0;
  v_is_authorized boolean := false;
begin
  if p_creator_order_id is null or p_actor_user_id is null
     or nullif(btrim(p_reason),'') is null then
    raise exception 'creator order, actor and reason are required' using errcode='22023';
  end if;

  select * into strict v_creator_order
  from public.kp_creator_orders
  where id=p_creator_order_id
  for update;

  select * into strict v_order
  from public.kp_orders
  where id=v_creator_order.order_id
  for update;

  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id=v_creator_order.creator_id
      and m.user_id=p_actor_user_id
      and m.status='active'
      and m.membership_role in ('owner','manager','fulfilment')
  ) or exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id=p_actor_user_id
      and a.active=true
      and a.role in ('operations','superadmin')
  ) into v_is_authorized;

  if not v_is_authorized then
    raise exception 'actor is not authorized to complete this creator production' using errcode='42501';
  end if;

  if v_creator_order.status='ready' and exists (
    select 1 from public.kp_fulfilment_events
    where creator_order_id=p_creator_order_id and event_type='production_completed'
  ) then
    return jsonb_build_object('completed',true,'replayed',true,'creator_order_id',p_creator_order_id);
  end if;

  if v_creator_order.status not in ('processing','ready') then
    raise exception 'creator order must be processing before production can be completed' using errcode='55000';
  end if;

  if v_order.payment_state <> 'verified' then
    raise exception 'verified customer payment is required before production earnings can be released' using errcode='55000';
  end if;

  if exists (
    select 1
    from public.kp_delivery_clearance_events e
    where e.creator_order_id=p_creator_order_id
      and e.clearance_type in ('refund_dispute','reconciliation')
      and e.cleared=false
      and e.id = (
        select e2.id
        from public.kp_delivery_clearance_events e2
        where e2.creator_order_id=e.creator_order_id
          and e2.clearance_type=e.clearance_type
        order by e2.created_at desc,e2.id desc
        limit 1
      )
  ) then
    raise exception 'active refund, dispute or reconciliation hold blocks cashout eligibility' using errcode='55000';
  end if;

  insert into public.kp_fulfilment_events(
    creator_order_id,event_type,actor_user_id,confirmation_source,
    evidence_reference,reason,occurred_at
  ) values (
    p_creator_order_id,'production_completed',p_actor_user_id,'operations',
    p_evidence_reference,btrim(p_reason),now()
  ) returning id into v_event_id;

  update public.kp_creator_orders
  set status='ready'
  where id=p_creator_order_id;

  with eligible as (
    select l.id
    from public.kp_creator_ledger l
    join public.kp_order_items oi on oi.id=l.order_item_id
    where oi.creator_order_id=p_creator_order_id
      and l.eligibility_state='pending'
      and l.entry_type='sale_pending'
  ), changed as (
    update public.kp_creator_ledger l
    set eligibility_state='available',eligible_at=now(),entry_type='sale_available',
        metadata=l.metadata || jsonb_build_object(
          'production_completed_event_id',v_event_id,
          'cashout_eligibility_basis','verified_payment_and_production_complete'
        )
    from eligible e
    where l.id=e.id
    returning l.id
  )
  insert into public.kp_ledger_state_events(
    ledger_entry_id,state,reason_code,reference_id,actor_user_id
  )
  select id,'available','production_completed',v_event_id,p_actor_user_id
  from changed;

  get diagnostics v_ledger_count = row_count;
  return jsonb_build_object(
    'completed',true,'replayed',false,'creator_order_id',p_creator_order_id,
    'production_event_id',v_event_id,'ledger_entries_released',v_ledger_count
  );
end;
$$;

revoke all on function private.kp_mark_production_complete(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function private.kp_mark_production_complete(uuid,uuid,text,text)
  to service_role;

create or replace function public.kp_mark_production_complete(
  p_creator_order_id uuid,
  p_actor_user_id uuid,
  p_reason text,
  p_evidence_reference text default null
) returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.kp_mark_production_complete(
    p_creator_order_id,p_actor_user_id,p_reason,p_evidence_reference
  );
$$;
revoke all on function public.kp_mark_production_complete(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function public.kp_mark_production_complete(uuid,uuid,text,text)
  to service_role;

commit;
