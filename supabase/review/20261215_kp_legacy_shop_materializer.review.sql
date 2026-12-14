-- KREATIVE POD typed legacy shop materializer (review only).
-- Depends on foundation, Stage 1 addendum and 20261215 archive stage.
-- No historical ledger entries are created; legacy payments remain historical.
begin;

-- Protected typed legacy details supplement the immutable source archive.
-- These tables are private and never exposed through PostgREST browser grants.
create table if not exists private.kp_legacy_product_details (
  product_id uuid primary key references public.kp_products(id) on delete restrict,
  source_product_id uuid not null unique,
  image_url text,
  product_images text[] not null default '{}',
  size_options text[] not null default '{}',
  color_options text[] not null default '{}',
  customization_enabled boolean not null default false,
  customization_fee_kes numeric,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_order_private_details (
  order_id uuid primary key references public.kp_orders(id) on delete restrict,
  source_order_id uuid not null unique,
  customer_name text not null,
  customer_email text not null,
  customer_phone text not null,
  fulfillment_method text not null,
  delivery_details text not null default '',
  paid_at timestamptz,
  fulfillment_updated_at timestamptz,
  completed_at timestamptz,
  estimated_ready_date date,
  estimated_dispatch_date date,
  estimated_delivery_from date,
  estimated_delivery_to date,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_order_item_private_details (
  order_item_id uuid primary key references public.kp_order_items(id) on delete restrict,
  source_order_item_id uuid not null unique,
  selected_size text,
  selected_color text,
  custom_name text,
  custom_number text,
  customization_fee_kes numeric not null default 0,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_payment_evidence (
  payment_id uuid primary key references public.kp_payments(id) on delete restrict,
  source_payment_id uuid not null unique,
  provider_payload jsonb not null default '{}'::jsonb,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

revoke all on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence
from public,anon,authenticated;
grant select,insert on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence to service_role;

create or replace function private.kp_legacy_deterministic_uuid(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_product_details(
      product_id,source_product_id,image_url,product_images,size_options,color_options,
      customization_enabled,customization_fee_kes,source_payload_sha256
    ) values (
      v_id,(r_row.source_record_id)::uuid,v->>'image_url',
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'product_images','[]'::jsonb))),'{}'::text[]),
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'size_options','[]'::jsonb))),'{}'::text[]),
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'color_options','[]'::jsonb))),'{}'::text[]),
      coalesce((v->>'customization_enabled')::boolean,false),
      nullif(v->>'customization_fee_kes','')::numeric,r_row.source_payload_sha256
    ) on conflict(product_id) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_order_private_details(
      order_id,source_order_id,customer_name,customer_email,customer_phone,fulfillment_method,
      delivery_details,paid_at,fulfillment_updated_at,completed_at,estimated_ready_date,
      estimated_dispatch_date,estimated_delivery_from,estimated_delivery_to,source_payload_sha256
    ) values (
      v_order_id,(r_row.source_record_id)::uuid,v->>'customer_name',v->>'customer_email',
      v->>'customer_phone',v->>'fulfillment',coalesce(v->>'delivery_details',''),
      nullif(v->>'paid_at','')::timestamptz,nullif(v->>'fulfillment_updated_at','')::timestamptz,
      nullif(v->>'completed_at','')::timestamptz,nullif(v->>'estimated_ready_date','')::date,
      nullif(v->>'estimated_dispatch_date','')::date,nullif(v->>'estimated_delivery_from','')::date,
      nullif(v->>'estimated_delivery_to','')::date,r_row.source_payload_sha256
    ) on conflict(order_id) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_order_item_private_details(
      order_item_id,source_order_item_id,selected_size,selected_color,custom_name,custom_number,
      customization_fee_kes,source_payload_sha256
    ) values (
      v_item_id,(r_row.source_record_id)::uuid,v->>'selected_size',v->>'selected_color',
      v->>'custom_name',v->>'custom_number',coalesce(nullif(v->>'customization_fee_kes','')::numeric,0),
      r_row.source_payload_sha256
    ) on conflict(order_item_id) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_payment_evidence(payment_id,source_payment_id,provider_payload,source_payload_sha256)
    values(v_id,(r_row.source_record_id)::uuid,coalesce(v->'provider_payload','{}'::jsonb),r_row.source_payload_sha256)
    on conflict(payment_id) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(
      id,product_id,event_type,quantity_delta,reference_type,reference_id,actor_user_id,reason,created_at
    ) values(
      v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,
      case when nullif(v->>'order_id','') is not null then 'legacy_order' else 'legacy_stock_movement' end,
      case when nullif(v->>'order_id','') is not null
        then private.kp_legacy_deterministic_uuid('order',v->>'order_id') else v_event_id end,
      case when nullif(v->>'actor_id','') is not null and exists(
        select 1 from auth.users u where u.id=(v->>'actor_id')::uuid
      ) then (v->>'actor_id')::uuid else null end,
      v->>'reason',coalesce(nullif(v->>'created_at','')::timestamptz,now())
    )
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(
      id,creator_order_id,event_type,actor_user_id,confirmation_source,evidence_reference,reason,occurred_at,created_at
    ) values(
      v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      case when v_event_type in ('delivery_confirmed','collection_confirmed') then 'operations' else null end,
      null,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now())
    ) on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;

commit;
),
  imported_at timestamptz not null default now()
);
create table if not exists private.kp_legacy_order_private_details (
  order_id uuid primary key references public.kp_orders(id) on delete restrict,
  source_order_id uuid not null unique,
  customer_name text not null,
  customer_email text not null,
  customer_phone text not null,
  fulfillment_method text not null,
  delivery_details text not null default '',
  paid_at timestamptz,
  fulfillment_updated_at timestamptz,
  completed_at timestamptz,
  estimated_ready_date date,
  estimated_dispatch_date date,
  estimated_delivery_from date,
  estimated_delivery_to date,
  source_payload_sha256 text not null check(source_payload_sha256 ~ '^[0-9a-f]{64}(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(id,product_id,event_type,quantity_delta,reference_type,reference_id,reason,created_at)
    values(v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,'legacy_stock_movement',v_event_id,v->>'reason',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(id,creator_order_id,event_type,actor_user_id,reason,occurred_at,created_at)
    values(v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;

commit;
),
  imported_at timestamptz not null default now()
);
create table if not exists private.kp_legacy_order_item_private_details (
  order_item_id uuid primary key references public.kp_order_items(id) on delete restrict,
  source_order_item_id uuid not null unique,
  selected_size text,
  selected_color text,
  custom_name text,
  custom_number text,
  customization_fee_kes numeric not null default 0,
  source_payload_sha256 text not null check(source_payload_sha256 ~ '^[0-9a-f]{64}(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(id,product_id,event_type,quantity_delta,reference_type,reference_id,reason,created_at)
    values(v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,'legacy_stock_movement',v_event_id,v->>'reason',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(id,creator_order_id,event_type,actor_user_id,reason,occurred_at,created_at)
    values(v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;

commit;
),
  imported_at timestamptz not null default now()
);
create table if not exists private.kp_legacy_payment_evidence (
  payment_id uuid primary key references public.kp_payments(id) on delete restrict,
  source_payment_id uuid not null unique,
  provider_payload jsonb not null default '{}'::jsonb,
  source_payload_sha256 text not null check(source_payload_sha256 ~ '^[0-9a-f]{64}(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(id,product_id,event_type,quantity_delta,reference_type,reference_id,reason,created_at)
    values(v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,'legacy_stock_movement',v_event_id,v->>'reason',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(id,creator_order_id,event_type,actor_user_id,reason,occurred_at,created_at)
    values(v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;

commit;
),
  imported_at timestamptz not null default now()
);
revoke all on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence
from public,anon,authenticated;
grant select,insert on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence to service_role;

create or replace function private.kp_legacy_deterministic_uuid(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(id,product_id,event_type,quantity_delta,reference_type,reference_id,reason,created_at)
    values(v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,'legacy_stock_movement',v_event_id,v->>'reason',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(id,creator_order_id,event_type,actor_user_id,reason,occurred_at,created_at)
    values(v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;

commit;
