-- KREATIVE POD legacy shop archive/import stage (review artifact).
-- NOT A PRODUCTION MIGRATION. Depends on the foundation + Stage 1 addendum.
-- This stage preserves every source column as canonical JSONB before any
-- transformation. It intentionally does NOT create marketplace sales/earnings.
-- A later typed materializer must map the archive into kp_* and reconcile it.

begin;

create schema if not exists private;

create table if not exists private.kp_legacy_shop_archive (
  source_system text not null check (source_system = 'timau_union_fc_shop'),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  source_payload jsonb not null,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  source_created_at timestamptz,
  source_updated_at timestamptz,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  archived_at timestamptz not null default clock_timestamp(),
  primary key (source_system, source_entity, source_record_id, batch_id)
);

create index if not exists kp_legacy_shop_archive_batch_idx
  on private.kp_legacy_shop_archive(batch_id, source_entity);
create index if not exists kp_legacy_shop_archive_payload_gin
  on private.kp_legacy_shop_archive using gin(source_payload jsonb_path_ops);

revoke all on private.kp_legacy_shop_archive from public, anon, authenticated;
grant select, insert on private.kp_legacy_shop_archive to service_role;

drop trigger if exists kp_legacy_shop_archive_immutable on private.kp_legacy_shop_archive;
create trigger kp_legacy_shop_archive_immutable
before update or delete on private.kp_legacy_shop_archive
for each row execute function private.kp_stage1_reject_mutation();

create or replace function private.kp_capture_legacy_shop_snapshot(
  p_batch_id uuid,
  p_dry_run boolean default true
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_entity text;
  v_table text;
  v_row record;
  v_payload jsonb;
  v_id text;
  v_hash text;
  v_existing_hash text;
  v_count bigint;
  v_inserted bigint;
  v_existing bigint;
  v_conflicts bigint;
  v_orphans bigint;
  v_order_kes numeric;
  v_line_kes numeric;
  v_payment_kes numeric;
  v_payment_success_kes numeric;
  v_payment_other_kes numeric;
  v_stock_mismatch_count bigint;
  v_duplicate_source_maps bigint;
  v_duplicate_target_maps bigint;
  v_stock_report jsonb := '[]'::jsonb;
  v_report jsonb := '{}'::jsonb;
  v_entities text[] := array[
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  ];
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-shop:' || p_batch_id::text, 0));
  if not exists (
    select 1 from public.kp_migration_batches b
    where b.id = p_batch_id
      and b.source_system = 'timau_union_fc_shop'
      and (b.state in ('planned','running') or (b.state='validated' and p_dry_run))
  ) then
    raise exception 'valid planned/running Timau shop migration batch required'
      using errcode = '22023';
  end if;

  -- Block concurrent writes to the six legacy source tables while the snapshot
  -- is read/captured. SHARE locks allow readers but prevent concurrent DML.
  lock table public.shop_products, public.shop_orders, public.shop_order_items,
    public.shop_payments, public.shop_stock_movements, public.shop_fulfillment_events
    in share mode;

  foreach v_entity in array v_entities loop
    v_table := v_entity;
    v_count := 0; v_inserted := 0; v_existing := 0;
    v_conflicts := 0; v_orphans := 0;
    v_order_kes := 0; v_line_kes := 0; v_payment_kes := 0;
    v_payment_success_kes := 0; v_payment_other_kes := 0;

    for v_row in execute format(
      'select to_jsonb(s) as payload from public.%I s order by s.id',
      v_table
    ) loop
      v_payload := v_row.payload;
      v_id := v_payload ->> 'id';
      if v_id is null then
        raise exception 'source row without id in %', v_entity using errcode = '23502';
      end if;

      v_hash := encode(
        extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256'),
        'hex'
      );
      v_count := v_count + 1;
      if v_entity = 'shop_orders' then
        v_order_kes := v_order_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
      elsif v_entity = 'shop_order_items' then
        v_line_kes := v_line_kes + coalesce(nullif(v_payload ->> 'line_total_kes','')::numeric,0)
          + coalesce(nullif(v_payload ->> 'customization_fee_kes','')::numeric,0);
      elsif v_entity = 'shop_payments' then
        v_payment_kes := v_payment_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        if lower(coalesce(v_payload ->> 'status',''))='success' then
          v_payment_success_kes := v_payment_success_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        else
          v_payment_other_kes := v_payment_other_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        end if;
      end if;

      select a.source_payload_sha256 into v_existing_hash
      from private.kp_legacy_shop_archive a
      where a.source_system = 'timau_union_fc_shop'
        and a.source_entity = v_entity
        and a.source_record_id = v_id
        and a.batch_id = p_batch_id;

      if found then
        if v_existing_hash = v_hash then
          v_existing := v_existing + 1;
        else
          v_conflicts := v_conflicts + 1;
        end if;
      elsif not p_dry_run then
        insert into private.kp_legacy_shop_archive(
          source_system, source_entity, source_record_id, source_payload,
          source_payload_sha256, source_created_at, source_updated_at, batch_id
        ) values (
          'timau_union_fc_shop', v_entity, v_id, v_payload, v_hash,
          nullif(v_payload ->> 'created_at','')::timestamptz,
          nullif(v_payload ->> 'updated_at','')::timestamptz,
          p_batch_id
        );
        v_inserted := v_inserted + 1;
      end if;

      -- Detect broken source references without guessing replacements.
      if v_entity = 'shop_order_items' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_order_items' and not exists (
        select 1 from public.shop_products p where p.id::text = v_payload ->> 'product_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_payments' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_stock_movements' and not exists (
        select 1 from public.shop_products p where p.id::text = v_payload ->> 'product_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_stock_movements'
        and nullif(v_payload ->> 'order_id','') is not null
        and not exists (select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id')
      then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_fulfillment_events' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
    end loop;

    v_report := v_report || jsonb_build_object(v_entity, jsonb_build_object(
      'source_rows', v_count,
      'archived_now', v_inserted,
      'already_archived_unchanged', v_existing,
      'payload_conflicts', v_conflicts,
      'orphaned_references', v_orphans,
      'reconciliation', jsonb_build_object(
        'order_amount_kes', v_order_kes,
        'line_total_plus_customization_kes', v_line_kes,
        'payment_attempts_amount_kes', v_payment_kes,
        'successful_payment_amount_kes', v_payment_success_kes,
        'non_success_payment_attempts_amount_kes', v_payment_other_kes
      )
    ));
  end loop;

  select count(*) into v_stock_mismatch_count
  from public.shop_products p
  where p.stock_quantity <> coalesce((
    select sum(m.quantity_change)::bigint
    from public.shop_stock_movements m where m.product_id = p.id
  ), 0);

  select coalesce(jsonb_agg(jsonb_build_object(
    'product_id',r.product_id,
    'product_name',r.product_name,
    'stock_quantity',r.stock_quantity,
    'movement_delta',r.movement_delta,
    'difference',r.stock_quantity-r.movement_delta
  ) order by r.product_id),'[]'::jsonb)
  into v_stock_report
  from (
    select p.id::text as product_id,p.name as product_name,p.stock_quantity,
      coalesce(sum(m.quantity_change),0)::bigint as movement_delta
    from public.shop_products p
    left join public.shop_stock_movements m on m.product_id=p.id
    group by p.id,p.name,p.stock_quantity
  ) r;

  select count(*) into v_duplicate_source_maps
  from (
    select source_system, source_entity, source_record_id, target_entity
    from public.kp_source_record_map
    group by source_system, source_entity, source_record_id, target_entity
    having count(*) > 1
  ) d;

  select count(*) into v_duplicate_target_maps
  from (
    select target_entity, target_record_id
    from public.kp_source_record_map
    group by target_entity, target_record_id
    having count(*) > 1
  ) d;

  if exists (
    select 1 from jsonb_each(v_report) e
    where coalesce((e.value ->> 'payload_conflicts')::bigint,0) > 0
       or coalesce((e.value ->> 'orphaned_references')::bigint,0) > 0
  ) or v_stock_mismatch_count > 0 or v_duplicate_source_maps > 0 or v_duplicate_target_maps > 0 then
    if p_dry_run then
      return jsonb_build_object(
        'batch_id', p_batch_id, 'dry_run', true,
        'status', 'blocked', 'entities', v_report,
        'stock_mismatch_products', v_stock_mismatch_count,
        'per_product_stock_reconciliation', v_stock_report,
        'duplicate_source_mappings', v_duplicate_source_maps,
        'duplicate_target_mappings', v_duplicate_target_maps
      );
    end if;
    -- Raising aborts the function statement and rolls back every archive insert
    -- from this invocation. A failed import cannot leave a partial snapshot.
    raise exception 'legacy archive blocked by payload conflicts or orphaned references'
      using errcode = '23514';
  end if;

  return jsonb_build_object(
    'batch_id', p_batch_id, 'dry_run', p_dry_run,
    'status', case when p_dry_run then 'preview_only' else 'archive_captured' end,
    'entities', v_report,
    'stock_mismatch_products', v_stock_mismatch_count,
    'per_product_stock_reconciliation', v_stock_report,
    'duplicate_source_mappings', v_duplicate_source_maps,
    'duplicate_target_mappings', v_duplicate_target_maps
  );
end;
$$;

revoke all on function private.kp_capture_legacy_shop_snapshot(uuid,boolean)
  from public, anon, authenticated;
grant execute on function private.kp_capture_legacy_shop_snapshot(uuid,boolean)
  to service_role;

commit;

-- Important scope: this is a lossless, idempotent private source archive stage.
-- It is not the typed kp_* materializer and does not establish cutover readiness.
