-- KREATIVE POD — checkout-bound share attribution (REVIEW ONLY)
-- Apply after operations kernel and share attribution schema.
-- Does not change legacy club-shop checkout or production data.
begin;

create or replace function private.kp_attach_checkout_share_attribution(
  p_order_id uuid,
  p_items jsonb
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_item record;
  v_link public.kp_product_share_links%rowtype;
  v_attached integer := 0;
begin
  if p_order_id is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 50 then
    raise exception 'invalid checkout attribution' using errcode='22023';
  end if;

  for v_item in
    select x.product_id, nullif(x.share_token,'') as share_token
    from jsonb_to_recordset(p_items) as x(product_id uuid, share_token text)
    order by x.product_id
  loop
    if v_item.share_token is null then continue; end if;
    if v_item.share_token !~ '^[0-9a-f]{64}

    select * into v_link
    from public.kp_product_share_links
    where token_sha256=encode(sha256(convert_to(v_item.share_token,'UTF8')),'hex')
      and product_id=v_item.product_id
      and active=true
      and (expires_at is null or expires_at>now())
      and revoked_at is null
    for share;
    if not found then
      -- A stale/revoked link must never prevent a legitimate checkout.
      -- It simply receives no attribution.
      continue;
    end if;

    update public.kp_order_items oi
    set share_link_id=v_link.id,
        share_token_sha256=v_link.token_sha256
    from public.kp_creator_orders co
    where oi.creator_order_id=co.id
      and co.order_id=p_order_id
      and oi.product_id=v_item.product_id
      and oi.creator_id=v_link.creator_id;
    if not found then
      continue;
    end if;

    insert into public.kp_product_engagement_events(
      share_link_id,product_id,creator_id,event_type,event_key,order_id
    ) values (
      v_link.id,v_link.product_id,v_link.creator_id,'checkout_started',
      encode(sha256(convert_to(v_link.id::text||':'||p_order_id::text,'UTF8')),'hex'),
      null
    ) on conflict(event_key) do nothing;
    v_attached:=v_attached+1;
  end loop;

  return jsonb_build_object('attributed_lines',v_attached);
end;
$$;

revoke all on function private.kp_attach_checkout_share_attribution(uuid,jsonb) from public,anon,authenticated;
grant execute on function private.kp_attach_checkout_share_attribution(uuid,jsonb) to service_role;

create or replace function private.kp_record_share_purchase_attribution()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_order_id uuid;
  v_item record;
begin
  if new.state <> 'verified' then return new; end if;
  select order_id into v_order_id from public.kp_payments where id=new.payment_id;
  if v_order_id is null then return new; end if;

  for v_item in
    select oi.id,oi.product_id,oi.creator_id,oi.share_link_id
    from public.kp_order_items oi
    join public.kp_creator_orders co on co.id=oi.creator_order_id
    where co.order_id=v_order_id and oi.share_link_id is not null
  loop
    insert into public.kp_product_engagement_events(
      share_link_id,product_id,creator_id,event_type,event_key,order_id
    ) values (
      v_item.share_link_id,v_item.product_id,v_item.creator_id,'purchase_attributed',
      encode(sha256(convert_to('purchase:'||v_item.id::text,'UTF8')),'hex'),
      v_order_id
    ) on conflict(event_key) do nothing;
  end loop;
  return new;
end;
$$;
revoke all on function private.kp_record_share_purchase_attribution() from public,anon,authenticated;
drop trigger if exists kp_payment_share_purchase_attribution on public.kp_payment_state_events;
create trigger kp_payment_share_purchase_attribution
after insert on public.kp_payment_state_events
for each row execute function private.kp_record_share_purchase_attribution();

commit;
 then
      continue;
    end if;

    select * into v_link
    from public.kp_product_share_links
    where token_sha256=encode(sha256(convert_to(v_item.share_token,'UTF8')),'hex')
      and product_id=v_item.product_id
      and active=true
      and (expires_at is null or expires_at>now())
      and revoked_at is null
    for share;
    if not found then
      raise exception 'share attribution is invalid or expired' using errcode='22023';
    end if;

    update public.kp_order_items oi
    set share_link_id=v_link.id,
        share_token_sha256=v_link.token_sha256
    from public.kp_creator_orders co
    where oi.creator_order_id=co.id
      and co.order_id=p_order_id
      and oi.product_id=v_item.product_id
      and oi.creator_id=v_link.creator_id;
    if not found then
      raise exception 'share link does not match an order line' using errcode='23514';
    end if;

    insert into public.kp_product_engagement_events(
      share_link_id,product_id,creator_id,event_type,event_key,order_id
    ) values (
      v_link.id,v_link.product_id,v_link.creator_id,'checkout_started',
      encode(sha256(convert_to(v_link.id::text||':'||p_order_id::text,'UTF8')),'hex'),
      null
    ) on conflict(event_key) do nothing;
    v_attached:=v_attached+1;
  end loop;

  return jsonb_build_object('attributed_lines',v_attached);
end;
$$;

revoke all on function private.kp_attach_checkout_share_attribution(uuid,jsonb) from public,anon,authenticated;
grant execute on function private.kp_attach_checkout_share_attribution(uuid,jsonb) to service_role;

create or replace function private.kp_record_share_purchase_attribution()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_order_id uuid;
  v_item record;
begin
  if new.state <> 'verified' then return new; end if;
  select order_id into v_order_id from public.kp_payments where id=new.payment_id;
  if v_order_id is null then return new; end if;

  for v_item in
    select oi.id,oi.product_id,oi.creator_id,oi.share_link_id
    from public.kp_order_items oi
    join public.kp_creator_orders co on co.id=oi.creator_order_id
    where co.order_id=v_order_id and oi.share_link_id is not null
  loop
    insert into public.kp_product_engagement_events(
      share_link_id,product_id,creator_id,event_type,event_key,order_id
    ) values (
      v_item.share_link_id,v_item.product_id,v_item.creator_id,'purchase_attributed',
      encode(sha256(convert_to('purchase:'||v_item.id::text,'UTF8')),'hex'),
      v_order_id
    ) on conflict(event_key) do nothing;
  end loop;
  return new;
end;
$$;
revoke all on function private.kp_record_share_purchase_attribution() from public,anon,authenticated;
drop trigger if exists kp_payment_share_purchase_attribution on public.kp_payment_state_events;
create trigger kp_payment_share_purchase_attribution
after insert on public.kp_payment_state_events
for each row execute function private.kp_record_share_purchase_attribution();

commit;
