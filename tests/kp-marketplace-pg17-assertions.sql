\set ON_ERROR_STOP on
insert into auth.users(id) values ('00000000-0000-4000-8000-000000000001');
insert into public.kp_creators(id,slug,display_name,bio,status) values ('10000000-0000-4000-8000-000000000001','test-creator','Test Creator','Synthetic local test creator','active');
insert into public.kp_creator_members(creator_id,user_id,membership_role,status) values ('10000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000001','owner','active');
insert into public.kp_products(id,creator_id,title,slug,description,price_kes,status) values
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Test Tee','test-tee','Synthetic test item',100,'published');
insert into public.kp_product_variants(id,product_id,creator_id,sku,size_label,color_label,attributes) values
 ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','TEST-TEE-M','M','Black','{"test":true}');
insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values ('30000000-0000-4000-8000-000000000001',5,0);

do $$
declare c jsonb; ref text; paid boolean; expired integer; alert jsonb; oid uuid; lease jsonb; health jsonb; i integer;
begin
 c:=public.kp_create_checkout('[{"variant_id":"30000000-0000-4000-8000-000000000001","quantity":2}]'::jsonb,'test@example.invalid',null,0);
 ref:=c->>'reference';
 if (select quantity_reserved from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001')<>2 then raise exception 'reservation failed'; end if;
 if not exists(select 1 from private.kp_inventory_events where variant_id='30000000-0000-4000-8000-000000000001' and event_type='reserve' and reference_type='marketplace_order') then raise exception 'reservation event audit missing'; end if;
 paid:=public.kp_process_paystack_webhook('synthetic-event-1','charge.success',ref,20000,'KES','synthetic-transaction-1',repeat('a',64));
 if not paid then raise exception 'payment finalization failed'; end if;
 if not public.kp_process_paystack_webhook('synthetic-event-1','charge.success',ref,20000,'KES','synthetic-transaction-1',repeat('a',64)) then raise exception 'idempotent webhook processing failed'; end if;
 if (select quantity_on_hand from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001')<>3 then raise exception 'sale stock decrement failed'; end if;
 if (select quantity_reserved from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001')<>0 then raise exception 'reservation not cleared'; end if;

 c:=public.kp_create_checkout('[{"variant_id":"30000000-0000-4000-8000-000000000001","quantity":1}]'::jsonb,'test@example.invalid',null,0);
 oid:=(c->>'order_id')::uuid;
 paid:=public.kp_process_paystack_webhook('synthetic-event-mismatch','charge.success',c->>'reference',9999,'KES','synthetic-mismatch-txn',repeat('b',64));
 if paid then raise exception 'mismatched payment should not settle'; end if;
 if not exists(select 1 from public.kp_payment_reconciliations where order_id=oid and case_type='amount_mismatch') then raise exception 'amount mismatch reconciliation case missing'; end if;
 update public.kp_orders set expires_at=now()-interval '1 minute' where id=oid;
 expired:=public.kp_expire_unpaid_checkouts(20);
 if expired<>1 then raise exception 'expiry did not process exactly one order'; end if;
 if (select status from public.kp_orders where id=oid)<>'cancelled' then raise exception 'expired order not cancelled'; end if;
 if (select quantity_reserved from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000001')<>0 then raise exception 'expiry did not release stock'; end if;

 health:=public.kp_expiry_check_health(20,'ci');
 if not exists(select 1 from public.kp_ops_alert_outbox where event='expiry_scheduler_missed') then raise exception 'missed scheduler alert not recorded'; end if;
 -- Drain the mismatch and watchdog alerts before isolating the retry/recovery case below.
 loop
  alert:=public.kp_ops_alert_claim(30);
  exit when alert is null;
  if not public.kp_ops_alert_complete((alert->>'id')::uuid,(alert->>'lease_token')::uuid) then raise exception 'could not drain preceding operational alert'; end if;
 end loop;
 for i in 1..3 loop
  lease:=public.kp_expiry_scheduler_begin('ci-cycle-'||i||'-unique-key');
  if lease is null then raise exception 'scheduler lease not acquired'; end if;
  if not public.kp_expiry_scheduler_finish((lease->>'id')::uuid,(lease->>'lease_token')::uuid,true,i,null) then raise exception 'scheduler run record not finished'; end if;
 end loop;
 if (select count(*) from public.kp_expiry_scheduler_runs where status='succeeded')<>3 then raise exception 'three persisted scheduler cycles were not recorded'; end if;
 health:=public.kp_expiry_check_health(20,'ci');
 perform public.kp_enqueue_ops_alert('test-alert-1','test_delivery','high','ci','synthetic delivery test','{"source":"ci"}'::jsonb);
 alert:=public.kp_ops_alert_claim(30);
 if alert is null then raise exception 'alert claim failed'; end if;
 if not public.kp_ops_alert_retry((alert->>'id')::uuid,(alert->>'lease_token')::uuid,'synthetic_receiver_failure') then raise exception 'alert retry failed'; end if;
 update public.kp_ops_alert_outbox set next_attempt_at=now() where dedupe_key='test-alert-1';
 alert:=public.kp_ops_alert_claim(30);
 if alert is null then raise exception 'alert recovery claim failed'; end if;
 if not public.kp_ops_alert_complete((alert->>'id')::uuid,(alert->>'lease_token')::uuid) then raise exception 'alert completion failed'; end if;
 if (select status from public.kp_ops_alert_outbox where dedupe_key='test-alert-1')<>'delivered' then raise exception 'alert not delivered'; end if;
-- Exercise private-admin gate, audit writes and two-person refund separation.
insert into auth.users(id) values ('00000000-0000-4000-8000-000000000002');
insert into private.kp_marketplace_admins(user_id,role,active) values
 ('00000000-0000-4000-8000-000000000001','finance',true),
 ('00000000-0000-4000-8000-000000000002','superadmin',true);
insert into public.kp_payment_reconciliations(case_type,status,amount_kes,provider_reference,details)
values('late_payment','open',250,'SYNTH-REF','{}'::jsonb) returning id into oid;
perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',false);
perform public.kp_reconcile_payment_case(oid,'review','Reviewed synthetic late payment',null);
perform public.kp_reconcile_payment_case(oid,'authorize_refund','Refund approved by finance',null);
begin
 perform public.kp_reconcile_payment_case(oid,'confirm_refund','Attempt same-user confirmation','SYNTH-REFUND-1');
 raise exception 'same-admin refund confirmation should have been rejected';
exception when insufficient_privilege then null;
end;
perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',false);
perform public.kp_reconcile_payment_case(oid,'confirm_refund','Independent refund confirmation','SYNTH-REFUND-1');
perform public.kp_reconcile_payment_case(oid,'resolve','Independent confirmation reconciled',null);
if (select count(*) from private.kp_marketplace_audit where entity_type='payment_reconciliation' and entity_id=oid)<4 then
 raise exception 'admin actions were not fully audited';
end if;
end $$;
select 'PG17 marketplace transaction assertions passed' as result;
