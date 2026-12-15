-- Legacy shop archive/import tests. Disposable PostgreSQL only.
begin;

create table public.shop_products(
 id uuid primary key, name text not null, price_kes numeric not null,
 stock_quantity integer not null, active boolean not null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table public.shop_orders(
 id uuid primary key, order_number text not null, amount_kes numeric not null,
 status text not null, created_at timestamptz not null default now()
);
create table public.shop_order_items(
 id uuid primary key, order_id uuid not null, product_id uuid not null,
 product_name text not null, unit_price_kes numeric not null, quantity integer not null,
 line_total_kes numeric not null, customization_fee_kes numeric not null default 0,
 created_at timestamptz not null default now()
);
create table public.shop_payments(
 id uuid primary key, order_id uuid not null, reference text not null,
 amount_kes numeric not null, status text not null, provider_payload jsonb not null default '{}',
 created_at timestamptz not null default now()
);
create table public.shop_stock_movements(
 id uuid primary key, product_id uuid not null, movement_type text not null,
 quantity_change integer not null, quantity_before integer not null,
 quantity_after integer not null, reason text not null, created_at timestamptz not null default now()
);
create table public.shop_fulfillment_events(
 id uuid primary key, order_id uuid not null, previous_status text not null,
 new_status text not null, note text not null, created_at timestamptz not null default now()
);

insert into public.shop_products(id,name,price_kes,stock_quantity,active)
values('10000000-0000-4000-8000-000000000001','Legacy cap',500,4,true);
insert into public.shop_orders(id,order_number,amount_kes,status)
values('10000000-0000-4000-8000-000000000002','TUF-OLD-1',1000,'paid');
insert into public.shop_order_items(id,order_id,product_id,product_name,unit_price_kes,quantity,line_total_kes)
values('10000000-0000-4000-8000-000000000003',
'10000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','Legacy cap',500,2,1000);
insert into public.shop_payments(id,order_id,reference,amount_kes,status)
values('10000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000002','TUF-OLD-PAY-1',1000,'success');
insert into public.shop_stock_movements(id,product_id,movement_type,quantity_change,quantity_before,quantity_after,reason)
values
('10000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000001','opening_stock',6,0,6,'legacy opening'),
('10000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001','sale',-2,6,4,'legacy order');
insert into public.shop_fulfillment_events(id,order_id,previous_status,new_status,note)
values('10000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000002','processing','ready','ready for collection');

do $$
declare
 v_batch uuid := gen_random_uuid();
 v_report jsonb;
 v_archived bigint;
 v_conflict boolean := false;
 v_batch_two uuid := gen_random_uuid();
begin
 insert into public.kp_migration_batches(source_system,source_snapshot_at,dry_run,state)
 values('timau_union_fc_shop',clock_timestamp(),true,'planned') returning id into v_batch;

 v_report := private.kp_capture_legacy_shop_snapshot(v_batch,true);
 if v_report->>'status' <> 'preview_only' then raise exception 'dry-run should preview clean source'; end if;
 if (v_report->>'stock_mismatch_products')::int <> 0 then raise exception 'stock balance should reconcile'; end if;
 if jsonb_array_length(v_report->'per_product_stock_reconciliation')<>1 then
   raise exception 'per-product stock report missing';
 end if;
 if (v_report->'per_product_stock_reconciliation'->0->>'difference')::bigint<>0 then
   raise exception 'per-product stock difference should be zero';
 end if;
 if (v_report->'entities'->'shop_orders'->'reconciliation'->>'order_amount_kes')::numeric <> 1000 then
   raise exception 'order KES total mismatch';
 end if;
 if (v_report->'entities'->'shop_order_items'->'reconciliation'->>'line_total_plus_customization_kes')::numeric <> 1000 then
   raise exception 'order-line KES total mismatch';
 end if;
 if (v_report->'entities'->'shop_payments'->'reconciliation'->>'payment_attempts_amount_kes')::numeric <> 1000 then
   raise exception 'payment attempt KES total mismatch';
 end if;
 if (v_report->'entities'->'shop_payments'->'reconciliation'->>'successful_payment_amount_kes')::numeric <> 1000 then
   raise exception 'successful payment KES total mismatch';
 end if;
 if (v_report->'entities'->'shop_payments'->'reconciliation'->>'non_success_payment_attempts_amount_kes')::numeric <> 0 then
   raise exception 'non-success payment attempt KES total mismatch';
 end if;
 if (select count(*) from private.kp_legacy_shop_archive) <> 0 then
   raise exception 'dry-run wrote archive rows';
 end if;

 v_report := private.kp_capture_legacy_shop_snapshot(v_batch,false);
 if v_report->>'status' <> 'archive_captured' then raise exception 'archive capture failed'; end if;
 select count(*) into v_archived from private.kp_legacy_shop_archive;
 if v_archived <> 7 then raise exception 'expected six archived rows, got %',v_archived; end if;

 v_report := private.kp_capture_legacy_shop_snapshot(v_batch,false);
 if (v_report->'entities'->'shop_products'->>'already_archived_unchanged')::int <> 1 then
   raise exception 'repeat import was not idempotent';
 end if;
 if (select count(*) from private.kp_legacy_shop_archive) <> 7 then
   raise exception 'repeat import duplicated rows';
 end if;

 insert into public.shop_products(id,name,price_kes,stock_quantity,active)
 values('10000000-0000-4000-8000-000000000000','New row before conflict',250,1,true);
 insert into public.shop_stock_movements(id,product_id,movement_type,quantity_change,quantity_before,quantity_after,reason)
 values('10000000-0000-4000-8000-000000000008','10000000-0000-4000-8000-000000000000','opening_stock',1,0,1,'opening');
 update public.shop_products set stock_quantity=3
 where id='10000000-0000-4000-8000-000000000001';
 v_report := private.kp_capture_legacy_shop_snapshot(v_batch,true);
 if v_report->>'status' <> 'blocked' then raise exception 'changed source must block dry-run'; end if;

 begin
   perform private.kp_capture_legacy_shop_snapshot(v_batch,false);
 exception when check_violation then
   v_conflict := true;
 end;
 if not v_conflict then raise exception 'changed source must abort write import'; end if;
 if (select count(*) from private.kp_legacy_shop_archive) <> 7 then
   raise exception 'conflicting import must roll back rows inserted earlier in same call';
 end if;

 -- Restore a reconciled source balance before testing a new snapshot.
 update public.shop_products set stock_quantity=4 where id='10000000-0000-4000-8000-000000000001';
 -- A separate batch captures a fresh immutable source snapshot independently.
 insert into public.kp_migration_batches(source_system,source_snapshot_at,dry_run,state)
 values('timau_union_fc_shop',clock_timestamp(),true,'planned') returning id into v_batch_two;
 v_report := private.kp_capture_legacy_shop_snapshot(v_batch_two,true);
 if v_report->>'status'<>'preview_only' then raise exception 'second batch dry-run should preview'; end if;
 v_report := private.kp_capture_legacy_shop_snapshot(v_batch_two,false);
 if v_report->>'status'<>'archive_captured' then raise exception 'second batch should capture its own snapshot'; end if;
 if (select count(*) from private.kp_legacy_shop_archive where batch_id=v_batch_two)<>9 then
   raise exception 'second batch snapshot missing source rows';
 end if;

 begin
   update private.kp_legacy_shop_archive set source_payload='{}'::jsonb
   where batch_id=v_batch_two and source_entity='shop_products';
   raise exception 'archive unexpectedly allowed mutation';
 exception when sqlstate '55000' then
   null;
 end;

 -- Broken source foreign keys are reported and block capture; no target guesses.
 insert into public.shop_order_items(id,order_id,product_id,product_name,unit_price_kes,quantity,line_total_kes)
 values('10000000-0000-4000-8000-000000000009','10000000-0000-4000-8000-000000000099',
        '10000000-0000-4000-8000-000000000098','Orphan line',10,1,10);
 insert into public.kp_migration_batches(source_system,source_snapshot_at,dry_run,state)
 values('timau_union_fc_shop',clock_timestamp(),true,'planned') returning id into v_batch_two;
 v_report := private.kp_capture_legacy_shop_snapshot(v_batch_two,true);
 if v_report->>'status'<>'blocked' then raise exception 'orphan references must block dry-run'; end if;
 if (v_report->'entities'->'shop_order_items'->>'orphaned_references')::int<>2 then
   raise exception 'both orphan order and product references should be reported';
 end if;
end $$;

rollback;
