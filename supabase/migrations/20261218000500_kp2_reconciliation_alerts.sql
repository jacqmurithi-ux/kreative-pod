-- KREATIVE POD 2.0 — durable reconciliation lifecycle alerts
-- Isolated local/development migration. No production resources are changed.
begin;

create or replace function public.kp_reconciliation_alert_after_insert()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  perform public.kp_enqueue_ops_alert(
    'late_payment_unresolved:' || new.id::text,
    'late_payment_unresolved',
    'high',
    coalesce(nullif(current_setting('app.kp_environment', true), ''), 'UNLABELLED'),
    'A verified late payment requires manual finance/operations reconciliation.',
    jsonb_build_object('reconciliation_id', new.id, 'case_type', new.case_type, 'amount_kes', new.amount_kes)
  );
  return new;
end;
$$;

create or replace function public.kp_reconciliation_alert_after_update()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.status = 'refund_required' and old.status is distinct from new.status then
    perform public.kp_enqueue_ops_alert(
      'refund_awaiting_confirmation:' || new.id::text,
      'refund_awaiting_confirmation',
      'high',
      coalesce(nullif(current_setting('app.kp_environment', true), ''), 'UNLABELLED'),
      'A refund was authorised and is awaiting manual Paystack execution and independent confirmation.',
      jsonb_build_object('reconciliation_id', new.id, 'amount_kes', new.amount_kes)
    );
  end if;
  return new;
end;
$$;

drop trigger if exists kp_reconciliation_alert_insert on public.kp_payment_reconciliations;
create trigger kp_reconciliation_alert_insert
after insert on public.kp_payment_reconciliations
for each row execute function public.kp_reconciliation_alert_after_insert();

drop trigger if exists kp_reconciliation_alert_refund on public.kp_payment_reconciliations;
create trigger kp_reconciliation_alert_refund
after update of status on public.kp_payment_reconciliations
for each row execute function public.kp_reconciliation_alert_after_update();

revoke all on function public.kp_reconciliation_alert_after_insert() from public, anon, authenticated;
revoke all on function public.kp_reconciliation_alert_after_update() from public, anon, authenticated;

commit;
