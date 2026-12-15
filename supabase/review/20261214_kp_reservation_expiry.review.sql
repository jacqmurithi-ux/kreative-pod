-- KREATIVE POD — inventory reservation expiry worker
-- Review only; run after the operations kernel.
begin;
create or replace function private.kp_expire_inventory_reservations(p_now timestamptz default now())
returns integer
language plpgsql security definer set search_path = ''
as $$
declare v_res public.kp_inventory_reservations%rowtype; v_count integer := 0;
begin
  for v_res in
    select * from public.kp_inventory_reservations
    where state='held' and expires_at <= p_now
    order by variant_id,id
    for update skip locked
  loop
    update public.kp_variant_inventory
    set quantity_reserved=quantity_reserved-v_res.quantity,updated_at=p_now
    where variant_id=v_res.variant_id and quantity_reserved>=v_res.quantity;
    if not found then
      raise exception 'reservation expiry inventory invariant failed' using errcode='23514';
    end if;
    update public.kp_inventory_reservations
    set state='expired',released_at=p_now where id=v_res.id;
    insert into public.kp_inventory_events(
      variant_id,event_type,quantity_delta,reference_type,reference_id,reason
    ) values (
      v_res.variant_id,'release',-v_res.quantity,'order',v_res.order_id,'Checkout reservation expired'
    );
    v_count := v_count+1;
  end loop;
  return v_count;
end;
$$;
revoke all on function private.kp_expire_inventory_reservations(timestamptz) from public,anon,authenticated;
grant execute on function private.kp_expire_inventory_reservations(timestamptz) to service_role;

create or replace function public.kp_expire_inventory_reservations(p_now timestamptz default now())
returns integer
language sql security definer set search_path = ''
as $$ select private.kp_expire_inventory_reservations(p_now); $$;
revoke all on function public.kp_expire_inventory_reservations(timestamptz) from public,anon,authenticated;
grant execute on function public.kp_expire_inventory_reservations(timestamptz) to service_role;
commit;
