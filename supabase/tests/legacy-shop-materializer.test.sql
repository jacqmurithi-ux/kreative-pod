-- Typed legacy materializer tests. Disposable PostgreSQL only.
begin;
create table public.shop_products(
 id uuid primary key,name text not null,description text not null default '',image_url text,
 price_kes numeric not null,stock_quantity integer not null,active boolean not null,
 created_by uuid,updated_by uuid,created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),category text not null default 'Other',
 product_images text[] not null default '{}',size_options text[] not null default '{}',
 color_options text[] not null default '{}',customization_enabled boolean not null default false,
 customization_fee_kes numeric
);
create table public.shop_orders(
 id uuid primary key,order_number text not null,customer_name text not null,customer_email text not null,
 customer_phone text not null,fulfillment text not null,delivery_details text not null default '',
 currency text not null default 'KES',amount_kes numeric not null,status text not null,
 reservation_expires_at timestamptz not null default now(),created_at timestamptz not null default now(),
 paid_at timestamptz,fulfillment_status text not null default 'awaiting_processing',
 fulfillment_updated_at timestamptz,completed_at timestamptz,estimated_ready_date date,
 estimated_dispatch_date date,estimated_delivery_from date,estimated_delivery_to date,customer_id uuid
);
create table public.shop_order_items(
 id uuid primary key,order_id uuid not null,product_id uuid not null,product_name text not null,
 unit_price_kes numeric not null,quantity integer not null,line_total_kes numeric not null,
 selected_size text,selected_color text,custom_name text,custom_number text,
 customization_fee_kes numeric not null default 0,created_at timestamptz not null default now()
);
create table public.shop_payments(
 id uuid primary key,order_id uuid not null,provider text not null default 'paystack',
 reference text not null,amount_kes numeric not null,status text not null default 'initialized',
 provider_payload jsonb not null default '{}',created_at timestamptz not null default now(),verified_at timestamptz
);
create table public.shop_stock_movements(
 id uuid primary key,product_id uuid not null,movement_type text not null,
 quantity_change integer not null,quantity_before integer not null,quantity_after integer not null,
 reason text not null,order_id uuid,actor_id uuid,created_at timestamptz not null default now()
);
create table public.shop_fulfillment_events(
 id uuid primary key,order_id uuid not null,previous_status text not null,new_status text not null,
 note text not null default '',actor_id uuid,created_at timestamptz not null default now()
);

insert into public.shop_products(id,name,description,price_kes,stock_quantity,active,category,customization_enabled,customization_fee_kes)
values('20000000-0000-4000-8000-000000000001','Legacy cap','Test description',500,4,true,'Fan Merchandise',true,25);
insert into public.shop_orders(id,order_number,customer_name,customer_email,customer_phone,fulfillment,delivery_details,amount_kes,status,fulfillment_status)
values('20000000-0000-4000-8000-000000000002','TUF-LEGACY-1','Legacy Customer','legacy@example.test','0700000000','pickup','Collect at shop',1025,'paid','awaiting_processing');
insert into public.shop_order_items(id,order_id,product_id,product_name,unit_price_kes,quantity,line_total_kes,selected_size,selected_color,custom_name,custom_number,customization_fee_kes)
values('20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','Legacy cap',500,2,1000,'L','Navy','JACK','10',25);
insert into public.shop_payments(id,order_id,reference,amount_kes,status,provider_payload,verified_at)
values('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000002','TUF-LEGACY-PAY-1',1025,'success','{"legacy":"evidence"}',now());
insert into public.shop_stock_movements(id,product_id,movement_type,quantity_change,quantity_before,quantity_after,reason)
values
('20000000-0000-4000-8000-000000000005','20000000-0000-4000-8000-000000000001','opening_stock',6,0,6,'opening'),
('20000000-0000-4000-8000-000000000006','20000000-0000-4000-8000-000000000001','sale',-2,6,4,'legacy sale');
insert into public.shop_fulfillment_events(id,order_id,previous_status,new_status,note)
values('20000000-0000-4000-8000-000000000007','20000000-0000-4000-8000-000000000002','awaiting_processing','ready','ready for pickup');

do $$
declare
 v_creator uuid:=gen_random_uuid();
 v_batch uuid:=gen_random_uuid();
 v_result jsonb;
 v_product uuid:=private.kp_legacy_deterministic_uuid('product','20000000-0000-4000-8000-000000000001');
 v_variant uuid:=private.kp_legacy_deterministic_uuid('variant-default','20000000-0000-4000-8000-000000000001');
 v_order uuid:=private.kp_legacy_deterministic_uuid('order','20000000-0000-4000-8000-000000000002');
 v_item uuid:=private.kp_legacy_deterministic_uuid('order-item','20000000-0000-4000-8000-000000000003');
 v_bad_batch uuid;
 v_bad_product uuid:=private.kp_legacy_deterministic_uuid('product','20000000-0000-4000-8000-000000000021');
 v_bad_hash text;
 v_drift_detected boolean:=false;
 v_mapping_rejected boolean:=false;
 v_stock_arithmetic_rejected boolean:=false;
 v_manifest jsonb;
begin
 insert into public.kp_creators(id,slug,display_name,status)
 values(v_creator,'timau-union-fc-test','Timau Union FC Test','active');
 insert into public.kp_migration_batches(id,source_system,source_snapshot_at,dry_run,state)
 values(v_batch,'timau_union_fc_shop',clock_timestamp(),true,'planned');

 perform private.kp_capture_legacy_shop_snapshot(v_batch,true);
 perform private.kp_capture_legacy_shop_snapshot(v_batch,false);
 v_result:=private.kp_materialize_legacy_shop_batch(v_batch,v_creator,true);
 if v_result->>'status'<>'preview_only' then raise exception 'materializer dry-run failed'; end if;
 if (v_result->'per_order_amount_reconciliation'->0->>'difference_kes')::numeric<>0 then
   raise exception 'per-order line reconciliation difference should be zero';
 end if;
 if (v_result->'per_order_payment_reconciliation'->0->>'successful_payment_kes')::numeric<>1025 then
   raise exception 'successful payment reconciliation should equal order amount';
 end if;
 if (select count(*) from public.kp_products where id=v_product)<>0 then raise exception 'dry-run wrote products'; end if;

 v_result:=private.kp_materialize_legacy_shop_batch(v_batch,v_creator,false);
 if v_result->>'status'<>'materialized' then raise exception 'materializer write failed'; end if;
 if (select count(*) from public.kp_products where id=v_product and status='pending_review')<>1 then raise exception 'product not materialized'; end if;
 if (select quantity_on_hand from public.kp_variant_inventory where variant_id=v_variant)<>4 then raise exception 'variant stock balance not materialized'; end if;
 if (select legacy_stock_quantity from private.kp_legacy_product_details where product_id=v_product)<>4 then raise exception 'legacy aggregate stock snapshot missing'; end if;
 if (select count(*) from public.kp_orders where id=v_order and total_kes=1025 and payment_state='verified')<>1 then raise exception 'historical order state incorrect'; end if;
 if (select count(*) from public.kp_order_items where id=v_item and commission_bps_snapshot=0)<>1 then raise exception 'historical order item missing or commission snapshot not neutral'; end if;
 if (select count(*) from public.kp_payments where provider_reference='TUF-LEGACY-PAY-1' and state='verified')<>1 then raise exception 'historical payment missing'; end if;
 if (select count(*) from public.kp_payment_state_events where provider_event_id='legacy_import:20000000-0000-4000-8000-000000000004' and state='verified')<>1 then raise exception 'historical payment event missing'; end if;
 v_manifest:=private.kp_legacy_shop_reconciliation_manifest(v_batch,v_creator);
 if v_manifest->>'status'<>'reconciled' then
   raise exception 'complete source-to-target manifest should reconcile: %',v_manifest;
 end if;
 if (v_manifest->>'mapping_rows_expected')::int<>9
   or (v_manifest->>'mapping_rows_present')::int<>9
   or (v_manifest->>'missing_mappings')::int<>0
   or (v_manifest->>'wrong_target_mappings')::int<>0
   or (v_manifest->>'payload_hash_mismatches')::int<>0
   or (v_manifest->>'missing_target_rows')::int<>0
   or (v_manifest->>'target_content_mismatches')::int<>0
   or (v_manifest->>'missing_private_detail_rows')::int<>0 then
   raise exception 'manifest row-by-row reconciliation counters are not clean: %',v_manifest;
 end if;
 if (select count(*) from public.kp_creator_ledger where order_item_id=v_item)<>0 then raise exception 'legacy history must not create creator earnings'; end if;
 if (select customer_phone from private.kp_legacy_order_private_details where order_id=v_order)<>'0700000000' then raise exception 'typed private customer contact details missing'; end if;
 if (select customer_name from private.kp_legacy_order_private_details where order_id=v_order)<>'Legacy Customer' then raise exception 'typed private customer name missing'; end if;
 if (select custom_name from private.kp_legacy_order_item_private_details where order_item_id=v_item)<>'JACK' then raise exception 'typed private customisation history missing'; end if;
 if (select customization_fee_kes from private.kp_legacy_order_item_private_details where order_item_id=v_item)<>25 then raise exception 'typed private customization fee missing'; end if;
 if (select provider_payload->>'legacy' from private.kp_legacy_payment_evidence where payment_id=private.kp_legacy_deterministic_uuid('payment','20000000-0000-4000-8000-000000000004'))<>'evidence' then raise exception 'typed private payment evidence missing'; end if;
 begin
   update private.kp_legacy_order_private_details set customer_phone='0000000000' where order_id=v_order;
   raise exception 'private historical customer details unexpectedly mutable';
 exception when sqlstate '55000' then
   null;
 end;

 -- A second run must not duplicate target rows.
 perform private.kp_materialize_legacy_shop_batch(v_batch,v_creator,false);
 if (select count(*) from public.kp_products where id=v_product)<>1
   or (select count(*) from public.kp_orders where id=v_order)<>1
   or (select count(*) from public.kp_order_items where id=v_item)<>1 then
   raise exception 'repeat materialization duplicated target rows';
 end if;

 -- Target-content drift must be rejected on a retry without overwriting history.
 update public.kp_products set price_kes=501 where id=v_product;
 begin
   perform private.kp_materialize_legacy_shop_batch(v_batch,v_creator,false);
 exception when unique_violation then
   v_drift_detected:=true;
 end;
 if not v_drift_detected then raise exception 'target-content drift was not rejected'; end if;
 if (select price_kes from public.kp_products where id=v_product)<>501 then
   raise exception 'drift rejection unexpectedly overwrote target content';
 end if;
 update public.kp_products set price_kes=500 where id=v_product;

 -- The target mapping's unique constraint must prevent two source rows mapping
 -- to the same target entity/record pair.
 begin
   insert into public.kp_source_record_map(
     source_system,source_entity,source_record_id,target_entity,target_record_id,
     batch_id,source_payload_sha256
   ) values(
     'timau_union_fc_shop','shop_products','adversarial-duplicate-target',
     'kp_products',v_product,v_batch,repeat('a',64)
   );
   raise exception 'duplicate target mapping unexpectedly inserted';
 exception when unique_violation then
   null;
 end;

 -- A pre-existing mapping to the wrong target must abort the whole import.
 insert into public.shop_products(id,name,description,price_kes,stock_quantity,active,category)
 values('20000000-0000-4000-8000-000000000021','Wrong map test product','',75,0,true,'Test');
 v_bad_batch:=gen_random_uuid();
 insert into public.kp_migration_batches(id,source_system,source_snapshot_at,dry_run,state)
 values(v_bad_batch,'timau_union_fc_shop',clock_timestamp(),true,'planned');
 perform private.kp_capture_legacy_shop_snapshot(v_bad_batch,false);
 select source_payload_sha256 into v_bad_hash
 from private.kp_legacy_shop_archive
 where batch_id=v_bad_batch and source_entity='shop_products'
   and source_record_id='20000000-0000-4000-8000-000000000021';
 insert into public.kp_source_record_map(
   source_system,source_entity,source_record_id,target_entity,target_record_id,
   batch_id,source_payload_sha256
 ) values(
   'timau_union_fc_shop','shop_products','20000000-0000-4000-8000-000000000021',
   'kp_products',gen_random_uuid(),v_bad_batch,v_bad_hash
 );
 v_mapping_rejected:=false;
 begin
   perform private.kp_materialize_legacy_shop_batch(v_bad_batch,v_creator,false);
 exception when unique_violation then
   v_mapping_rejected:=true;
 end;
 if not v_mapping_rejected then raise exception 'wrong pre-existing source-to-target mapping was not rejected'; end if;
 if exists(select 1 from public.kp_products where id=v_bad_product) then
   raise exception 'wrong mapping rejection left a partially materialized product';
 end if;

 -- Stock arithmetic failure is isolated from stock-balance reconciliation:
 -- the product balance equals the movement sum, but before + delta != after.
 insert into public.shop_stock_movements(
   id,product_id,movement_type,quantity_change,quantity_before,quantity_after,reason
 ) values(
   '20000000-0000-4000-8000-000000000022',
   '20000000-0000-4000-8000-000000000001','adjustment',1,4,99,'adversarial arithmetic'
 );
 update public.shop_products set stock_quantity=5
 where id='20000000-0000-4000-8000-000000000001';
 v_bad_batch:=gen_random_uuid();
 insert into public.kp_migration_batches(id,source_system,source_snapshot_at,dry_run,state)
 values(v_bad_batch,'timau_union_fc_shop',clock_timestamp(),true,'planned');
 perform private.kp_capture_legacy_shop_snapshot(v_bad_batch,false);
 begin
   perform private.kp_materialize_legacy_shop_batch(v_bad_batch,v_creator,true);
 exception when check_violation then
   v_stock_arithmetic_rejected:=true;
 end;
 if not v_stock_arithmetic_rejected then raise exception 'inconsistent stock movement arithmetic was not rejected'; end if;
 delete from public.shop_stock_movements where id='20000000-0000-4000-8000-000000000022';
 update public.shop_products set stock_quantity=4
 where id='20000000-0000-4000-8000-000000000001';

 -- Simulate an interrupted materialization: product and order inserts happen
 -- before the invalid line violates the target quantity constraint. The entire
 -- function statement must roll back rather than leave partial target rows.
 insert into public.shop_products(id,name,description,price_kes,stock_quantity,active,category)
 values('20000000-0000-4000-8000-000000000011','Interrupted product','',100,0,true,'Test');
 insert into public.shop_orders(id,order_number,customer_name,customer_email,customer_phone,fulfillment,delivery_details,amount_kes,status,fulfillment_status)
 values('20000000-0000-4000-8000-000000000012','TUF-INTERRUPTED','Customer','customer@example.test','0700000001','pickup','',0,'pending_payment','awaiting_processing');
 insert into public.shop_order_items(id,order_id,product_id,product_name,unit_price_kes,quantity,line_total_kes)
 values('20000000-0000-4000-8000-000000000013','20000000-0000-4000-8000-000000000012','20000000-0000-4000-8000-000000000011','Interrupted product',100,0,0);

 v_batch:=gen_random_uuid();
 insert into public.kp_migration_batches(id,source_system,source_snapshot_at,dry_run,state)
 values(v_batch,'timau_union_fc_shop',clock_timestamp(),true,'planned');
 perform private.kp_capture_legacy_shop_snapshot(v_batch,true);
 perform private.kp_capture_legacy_shop_snapshot(v_batch,false);
 begin
   perform private.kp_materialize_legacy_shop_batch(v_batch,v_creator,false);
   raise exception 'invalid interrupted import unexpectedly succeeded';
 exception when check_violation then
   null;
 end;
 if exists(select 1 from public.kp_products where id=private.kp_legacy_deterministic_uuid('product','20000000-0000-4000-8000-000000000011'))
   or exists(select 1 from public.kp_orders where id=private.kp_legacy_deterministic_uuid('order','20000000-0000-4000-8000-000000000012')) then
   raise exception 'interrupted import left partial products or orders';
 end if;
end $$;
rollback;
