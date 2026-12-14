-- KREATIVE POD — APPEND-ONLY GUARDS FOR OPERATIONS EVENT STREAMS
-- Review only. Apply after foundation, onboarding addendum and operations kernel.
begin;
do $$
declare t text;
begin
  foreach t in array array[
    'kp_payment_state_events','kp_ledger_state_events',
    'kp_delivery_clearance_events','kp_payment_webhook_receipts'
  ] loop
    execute format('drop trigger if exists %I on public.%I',t||'_immutable',t);
    execute format(
      'create trigger %I before update or delete on public.%I for each row execute function private.kp_stage1_reject_mutation()',
      t||'_immutable',t
    );
  end loop;
end $$;

-- Only the first provider state event may transition a pending order automatically.
-- Later conflicting outcomes require an explicit reconciliation workflow; this
-- guard prevents a late success from consuming stock after a failed reservation.
create or replace function private.kp_guard_payment_state_transition()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_order_state text;
begin
  select o.payment_state into v_order_state
  from public.kp_payments p
  join public.kp_orders o on o.id=p.order_id
  where p.id=new.payment_id
  for update of o;
  if v_order_state is distinct from 'pending' then
    raise exception 'payment state transition requires reconciliation' using errcode='55000';
  end if;
  return new;
end;
$$;
revoke all on function private.kp_guard_payment_state_transition() from public,anon,authenticated;
drop trigger if exists kp_payment_state_transition_guard on public.kp_payment_state_events;
create trigger kp_payment_state_transition_guard
before insert on public.kp_payment_state_events
for each row execute function private.kp_guard_payment_state_transition();

commit;
