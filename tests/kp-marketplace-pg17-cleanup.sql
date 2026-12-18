\set ON_ERROR_STOP on
delete from private.kp_marketplace_audit where (entity_id in (select id from public.kp_orders) and entity_type='marketplace_order') or (entity_id in (select id from public.kp_payment_reconciliations) and entity_type='payment_reconciliation');
delete from private.kp_inventory_events where reference_type='marketplace_order' and reference_id in (select id from public.kp_orders);
truncate table public.kp_ops_alert_outbox,public.kp_expiry_scheduler_runs,public.kp_financial_ledger,
 public.kp_payment_reconciliations,public.kp_webhook_events,public.kp_payment_attempts,
 public.kp_order_items,public.kp_creator_orders,public.kp_orders;
