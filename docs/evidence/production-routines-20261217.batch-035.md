# Production routine evidence — final routine 166

- Capture date: 2026-12-17
- Production PostgreSQL: 17.11
- Source: read-only catalog query against project `owvvimydkjsjlrmnzvdi`
- Scope: `public` and `private` routines, global ordinal 166 only
- Ordering: `row_number() OVER (ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid), p.oid)`
- Result: 1 row returned at ordinal 166.
- Query mode: SELECT only. No production writes, grants, revokes, or candidate migrations.

## Captured metadata and definition

### Ordinal 166 — public.treasurer_submit_requisition(_title text, _amount_kes numeric, _category text, _purpose text, _receipt_reference text)

- Result: `uuid`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `v` (VOLATILE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_submit_requisition(_title text, _amount_kes numeric, _category text, _purpose text, _receipt_reference text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; rid uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not(adm or coalesce(r,array[]::text[]) && array['team_manager','coach','secretary','vice_chairman','media_team','sponsor_lead','player_welfare']::text[]) then raise exception 'Only Team Manager, Coach or an authorised club official may submit a requisition'; end if;
 if length(btrim(coalesce(_title,'')))<3 or _amount_kes is null or _amount_kes<=0 or _amount_kes>100000000000 or length(btrim(coalesce(_purpose,'')))<3 then raise exception 'Title, positive amount and purpose are required'; end if;
 insert into private.treasurer_records(record_type,title,amount_kes,category,receipt_reference,payload,status,created_by,updated_by,submitted_by)
 values('requisition',btrim(_title),_amount_kes,nullif(_category,''),nullif(_receipt_reference,''),jsonb_build_object('purpose',btrim(_purpose)),'pending',auth.uid(),auth.uid(),auth.uid()) returning id into rid;
 insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,new_data) values(auth.uid(),rid,'requisition_submitted',jsonb_build_object('title',_title,'amount_kes',_amount_kes::text,'category',_category,'purpose',_purpose));
 return rid;
end $function$
```

## Completeness note

This is the final single-row page at the current inventory endpoint. Ordinals are page coordinates from the stated ordering, not immutable identifiers; reconcile exact routine identities against the protected PostgreSQL 17.11 schema-only export when available. This capture alone does not certify the full inventory, ACL reconciliation, or release readiness.
