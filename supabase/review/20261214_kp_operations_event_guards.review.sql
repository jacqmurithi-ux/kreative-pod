-- KREATIVE POD — APPEND-ONLY GUARDS FOR OPERATIONS EVENT STREAMS
-- Review only. Apply after foundation, onboarding addendum and operations kernel.
begin;
do $$
declare t text;
begin
  foreach t in array array[
    'kp_payment_state_events','kp_ledger_state_events',
    'kp_delivery_clearance_events','kp_payment_webhook_receipts'
  ] loop
    execute format('drop trigger if exists %I on public.%I',t||'_immutable',t);
    execute format(
      'create trigger %I before update or delete on public.%I for each row execute function private.kp_stage1_reject_mutation()',
      t||'_immutable',t
    );
  end loop;
end $$;
commit;
