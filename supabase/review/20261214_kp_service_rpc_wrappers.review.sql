-- KREATIVE POD — service-role RPC surface for Edge Functions
-- No browser role may execute these wrappers.
begin;
create or replace function public.kp_create_checkout(
  p_items jsonb,p_customer_user_id uuid,p_customer_email text,
  p_scope_sha256 text,p_idempotency_key text,p_request_sha256 text
) returns jsonb
language sql security definer set search_path = ''
as $$
  select private.kp_create_checkout(
    p_items,p_customer_user_id,p_customer_email,
    p_scope_sha256,p_idempotency_key,p_request_sha256
  );
$$;
create or replace function public.kp_record_verified_payment(
  p_provider_event_id text,p_payload_sha256 text,p_provider_reference text,
  p_amount_kes bigint,p_currency text,p_state text,p_provider_verified_at timestamptz
) returns jsonb
language sql security definer set search_path = ''
as $$
  select private.kp_record_verified_payment(
    p_provider_event_id,p_payload_sha256,p_provider_reference,
    p_amount_kes,p_currency,p_state,p_provider_verified_at
  );
$$;
revoke all on function public.kp_create_checkout(jsonb,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function public.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public.kp_create_checkout(jsonb,uuid,text,text,text,text) to service_role;
grant execute on function public.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) to service_role;
commit;
