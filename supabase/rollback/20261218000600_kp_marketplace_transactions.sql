-- Explicit rollback for 20261218000600_kp_marketplace_transactions.sql.
-- This only removes the new marketplace transaction layer. It refuses to run while
-- transaction rows remain and never drops creator/catalogue, private audit/inventory,
-- club-shop, donation, Paystack, customer, or fulfilment legacy objects.
begin;
do $$
declare n bigint;
begin
 if current_setting('app.kp_allow_marketplace_rollback',true) is distinct from 'yes' then
  raise exception 'Set app.kp_allow_marketplace_rollback=yes explicitly for this rollback';
 end if;
 select (select count(*) from public.kp_order_items)
      +(select count(*) from public.kp_creator_orders)
      +(select count(*) from public.kp_payment_attempts)
      +(select count(*) from public.kp_webhook_events)
      +(select count(*) from public.kp_payment_reconciliations)
      +(select count(*) from public.kp_financial_ledger)
      +(select count(*) from public.kp_expiry_scheduler_runs)
      +(select count(*) from public.kp_ops_alert_outbox)
      +(select count(*) from public.kp_orders) into n;
 if n<>0 then raise exception 'Rollback refused: % transaction/operational rows remain',n; end if;
end $$;

drop trigger if exists kp_payment_reconciliation_alert_insert on public.kp_payment_reconciliations;
drop trigger if exists kp_payment_reconciliation_alert_update on public.kp_payment_reconciliations;

drop function if exists public.kp_reconciliation_alert_after_insert();
drop function if exists public.kp_reconciliation_alert_after_update();
drop function if exists public.kp_list_payment_reconciliations(text);
drop function if exists public.kp_reconcile_payment_case(uuid,text,text,text);
drop function if exists public.kp_process_paystack_webhook(text,text,text,bigint,text,text,text);
drop function if exists public.kp_expiry_check_health(integer,text);
drop function if exists public.kp_expiry_scheduler_finish(uuid,uuid,boolean,integer,text);
drop function if exists public.kp_expiry_scheduler_begin(text);
drop function if exists public.kp_ops_alert_retry(uuid,uuid,text);
drop function if exists public.kp_ops_alert_complete(uuid,uuid);
drop function if exists public.kp_ops_alert_claim(integer);
drop function if exists public.kp_enqueue_ops_alert(text,text,text,text,text,jsonb);
drop function if exists public.kp_expire_unpaid_checkouts(integer);
drop function if exists public.kp_finalize_paystack_payment(text,bigint,text,text,text);
drop function if exists public.kp_cancel_unpaid_checkout(text);
drop function if exists public.kp_create_checkout(jsonb,text,uuid,integer);

drop table if exists public.kp_ops_alert_outbox;
drop table if exists public.kp_expiry_scheduler_runs;
drop table if exists public.kp_financial_ledger;
drop table if exists public.kp_payment_reconciliations;
drop table if exists public.kp_webhook_events;
drop table if exists public.kp_payment_attempts;
drop table if exists public.kp_order_items;
drop table if exists public.kp_creator_orders;
drop table if exists public.kp_orders;
commit;
