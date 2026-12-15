# Production catalogue evidence — batch 03 (2026-12-15)

Status: PARTIAL, READ-ONLY CAPTURE. This is not the complete production export.

Project: `owvvimydkjsjlrmnzvdi`
Database version previously verified: PostgreSQL 17.11.0.003
Scope: marketplace-related ACL/function review plus shared schema and role metadata.
Capture method: read-only catalogue SELECT queries through the connected Supabase database tool.
No customer, order, payment, or other business-row data was queried.

## Schema ACLs captured

### public
Owner previously captured as `pg_database_owner`.
Privileges observed:
- PUBLIC: USAGE
- pg_database_owner: USAGE, CREATE
- postgres: USAGE
- anon: USAGE
- authenticated: USAGE
- service_role: USAGE

### private
Owner previously captured as `postgres`.
Privileges observed:
- postgres: USAGE, CREATE
- authenticated: USAGE
- service_role: USAGE

These are the catalogue ACL entries returned by the capture query. Effective access still requires role and membership analysis; do not infer effective permissions solely from direct ACLs.

## Role memberships captured

The catalogue returned these memberships (member -> granted role):
- authenticator -> anon (INHERIT false, SET true, ADMIN false)
- authenticator -> authenticated (INHERIT false, SET true, ADMIN false)
- authenticator -> service_role (INHERIT false, SET true, ADMIN false)
- postgres -> anon, authenticated, service_role, authenticator, pg_create_subscription, pg_monitor, pg_read_all_data, pg_signal_backend (ADMIN true, INHERIT true, SET true)
- supabase_realtime_admin -> anon, authenticated, service_role (INHERIT false, SET true, ADMIN false)
- supabase_storage_admin -> authenticator (INHERIT false, SET true, ADMIN false)
- postgres -> supabase_privileged_role (INHERIT true, SET true, ADMIN false)

This is a captured membership subset from the query's named role filter, not a complete inventory of every database role or membership.

## Full function definitions captured in this batch

### private.kp_adjust_variant_inventory(uuid, integer, text)
- Owner: postgres
- Returns: jsonb
- SECURITY DEFINER: true
- Configuration: search_path=''
- ACL: postgres EXECUTE; authenticated EXECUTE; neither grantable.

```sql
CREATE OR REPLACE FUNCTION private.kp_adjust_variant_inventory(p_variant_id uuid, p_delta integer, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_variant public.kp_product_variants%rowtype; v_qty integer;
begin
 if v_actor is null then raise exception 'authentication required' using errcode='28000'; end if;
 if p_delta=0 or p_delta is null then raise exception 'non-zero quantity change required' using errcode='22023'; end if;
 if p_reason is null or char_length(btrim(p_reason))<4 or char_length(p_reason)>500 then raise exception 'a reason of 4 to 500 characters is required' using errcode='22023'; end if;
 select * into v_variant from public.kp_product_variants where id=p_variant_id for update;
 if not found then raise exception 'variant not found' using errcode='P0002'; end if;
 if not (private.kp_is_creator_member(v_variant.creator_id) or private.kp_is_marketplace_admin()) then raise exception 'creator membership required' using errcode='42501'; end if;
 insert into public.kp_variant_inventory(variant_id) values(p_variant_id) on conflict(variant_id) do nothing;
 update public.kp_variant_inventory set quantity_on_hand=quantity_on_hand+p_delta,updated_at=now() where variant_id=p_variant_id and quantity_on_hand+p_delta>=quantity_reserved returning quantity_on_hand into v_qty;
 if not found then raise exception 'quantity cannot fall below reserved stock' using errcode='23514'; end if;
 insert into private.kp_inventory_events(variant_id,event_type,quantity_delta,actor_user_id,reason) values(p_variant_id,case when p_delta>0 then 'restock' else 'adjustment' end,p_delta,v_actor,btrim(p_reason));
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details) values(v_actor,'inventory_adjusted','product_variant',p_variant_id,jsonb_build_object('delta',p_delta,'quantity_on_hand',v_qty,'reason',btrim(p_reason)));
 return jsonb_build_object('variant_id',p_variant_id,'quantity_on_hand',v_qty);
end; $function$
```

### private.kp_initialize_variant_inventory()
- Owner: postgres
- Returns: trigger
- SECURITY DEFINER: true
- Configuration: search_path=''
- ACL: postgres EXECUTE only.

```sql
CREATE OR REPLACE FUNCTION private.kp_initialize_variant_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values(new.id,0,0) on conflict (variant_id) do nothing; return new; end; $function$
```

## Other catalogue observations from this run

- The scoped sequence query did not isolate marketplace-owned sequences. It returned unrelated sequences in the private schema; therefore it does not establish marketplace sequence ownership or effective privileges.
- The broad dependency query returned catalogue dependency rows but was too large for a complete, independently reviewable manifest in this capture. It must be rerun in bounded batches keyed by object class and exact relation/function OIDs.
- Default-privilege output was truncated in the tool response. No complete default-privilege conclusion is made here.
- Two additional function definitions above are complete in this artifact. The other five marketplace function definitions were returned in a separate tool response, but require their own bounded persisted evidence artifact and fetch-back verification.

## Explicit limitations

This batch does NOT complete:
- all marketplace function definitions and ACLs;
- per-table, per-sequence, per-function effective privilege checks;
- all role memberships;
- complete default privileges for all creators/schemas/object classes;
- sequence ownership/dependencies;
- complete external and internal dependency manifest;
- exact relation/column/constraint/index/policy/trigger export;
- sanitized reconstructable PostgreSQL baseline;
- candidate SQL statement-level reconciliation.

No production writes or candidate SQL changes were made. This evidence file itself is a documentation-only commit on the remediation branch.
