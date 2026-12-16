# Production marketplace function definitions — batch 36

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Capture: read-only `pg_get_functiondef` for all functions in schemas public/private with names LIKE 'kp_%'.
- Returned seven functions, all in schema `private`.
- Definitions below are copied from the database result. No production writes.

## Query

```sql
SELECT n.nspname AS schema_name, p.proname,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_functiondef(p.oid) AS function_definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname IN ('public','private')
  AND p.proname LIKE 'kp_%'
ORDER BY n.nspname, p.proname, identity_arguments
LIMIT 20;
```

## Definitions

### private.kp_adjust_variant_inventory(uuid, integer, text)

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

```sql
CREATE OR REPLACE FUNCTION private.kp_initialize_variant_inventory()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved) values(new.id,0,0) on conflict (variant_id) do nothing; return new; end; $function$
```

### private.kp_is_creator_member(uuid)

```sql
CREATE OR REPLACE FUNCTION private.kp_is_creator_member(p_creator_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id = p_creator_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
  );
$function$
```

### private.kp_is_marketplace_admin()

```sql
CREATE OR REPLACE FUNCTION private.kp_is_marketplace_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from private.kp_marketplace_admins a
    where a.user_id = (select auth.uid()) and a.active
  );
$function$
```

### private.kp_review_creator_application(uuid, text, text, text)

```sql
CREATE OR REPLACE FUNCTION private.kp_review_creator_application(p_application_id uuid, p_decision text, p_creator_slug text, p_reviewer_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
  v_app public.kp_creator_applications%rowtype;
  v_creator_id uuid;
begin
  if v_actor is null or not exists (
    select 1 from private.kp_marketplace_admins a
    where a.user_id=v_actor and a.active and a.role in ('operations','moderator','superadmin')
  ) then
    raise exception 'marketplace reviewer permission required' using errcode='42501';
  end if;

  if p_decision not in ('under_review','approved','rejected') then
    raise exception 'unsupported review decision' using errcode='22023';
  end if;

  if p_creator_slug is not null and p_creator_slug !~ '^[a-z0-9]+(-[a-z0-9]+)*$' then
    raise exception 'invalid creator slug' using errcode='22023';
  end if;

  select * into v_app
  from public.kp_creator_applications
  where id=p_application_id
  for update;

  if not found then
    raise exception 'application not found' using errcode='P0002';
  end if;

  if v_app.status not in ('submitted','under_review') then
    raise exception 'application is not reviewable' using errcode='55000';
  end if;

  if p_decision='approved' then
    if p_creator_slug is null then
      raise exception 'creator slug required for approval' using errcode='22023';
    end if;

    insert into public.kp_creators(slug,display_name,status)
    values(p_creator_slug,coalesce(nullif(btrim(v_app.business_name),''),v_app.display_name),'active')
    returning id into v_creator_id;

    insert into public.kp_creator_members(creator_id,user_id,membership_role,status)
    values(v_creator_id,v_app.applicant_user_id,'owner','active');

    update public.kp_creator_applications
      set status='approved',reviewer_user_id=v_actor,reviewed_at=now(),updated_at=now()
      where id=p_application_id;
  else
    update public.kp_creator_applications
      set status=p_decision,reviewer_user_id=v_actor,reviewed_at=now(),updated_at=now()
      where id=p_application_id;
  end if;

  if p_reviewer_note is not null and btrim(p_reviewer_note)<>'' then
    insert into private.kp_creator_application_notes(application_id,reviewer_user_id,note)
    values(p_application_id,v_actor,left(btrim(p_reviewer_note),2000));
  end if;

  insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details)
  values(v_actor,'creator_application_'||p_decision,'creator_application',p_application_id,
    jsonb_build_object('creator_id',v_creator_id,'applicant_user_id',v_app.applicant_user_id));

  return jsonb_build_object('application_id',p_application_id,'status',p_decision,'creator_id',v_creator_id);
end;
$function$
```

### private.kp_review_product(uuid, text, text)

```sql
CREATE OR REPLACE FUNCTION private.kp_review_product(p_product_id uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_product public.kp_products%rowtype;
begin
 if v_actor is null or not exists(select 1 from private.kp_marketplace_admins a where a.user_id=v_actor and a.active and a.role in ('operations','moderator','superadmin')) then raise exception 'marketplace reviewer permission required' using errcode='42501'; end if;
 if p_decision not in ('published','rejected') then raise exception 'decision must be published or rejected' using errcode='22023'; end if;
 select * into v_product from public.kp_products where id=p_product_id for update;
 if not found then raise exception 'product not found' using errcode='P0002'; end if;
 if v_product.status not in ('pending_review','rejected') then raise exception 'product is not reviewable' using errcode='55000'; end if;
 if p_decision='published' and not exists(select 1 from public.kp_product_variants v join public.kp_variant_inventory i on i.variant_id=v.id where v.product_id=p_product_id) then raise exception 'product needs at least one variant and inventory record' using errcode='23514'; end if;
 update public.kp_products set status=p_decision,updated_at=now() where id=p_product_id;
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details) values(v_actor,'product_'||p_decision,'product',p_product_id,jsonb_build_object('note',left(coalesce(p_note,''),500)));
 return jsonb_build_object('product_id',p_product_id,'status',p_decision);
end; $function$
```

### private.kp_submit_product_for_review(uuid)

```sql
CREATE OR REPLACE FUNCTION private.kp_submit_product_for_review(p_product_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_product public.kp_products%rowtype;
begin
 if v_actor is null then raise exception 'authentication required' using errcode='28000'; end if;
 select * into v_product from public.kp_products where id=p_product_id for update;
 if not found then raise exception 'product not found' using errcode='P0002'; end if;
 if not private.kp_is_creator_member(v_product.creator_id) then raise exception 'creator membership required' using errcode='42501'; end if;
 if v_product.status not in ('draft','rejected') then raise exception 'product is not eligible for review submission' using errcode='55000'; end if;
 if not exists(select 1 from public.kp_product_variants v join public.kp_variant_inventory i on i.variant_id=v.id where v.product_id=p_product_id) then raise exception 'at least one stocked variant is required' using errcode='23514'; end if;
 update public.kp_products set status='pending_review',updated_at=now() where id=p_product_id;
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details) values(v_actor,'product_submitted_for_review','product',p_product_id,'{}'::jsonb);
 return jsonb_build_object('product_id',p_product_id,'status','pending_review');
end; $function$
```

## Capture limits and next reconciliation

- The query was bounded by `LIMIT 20`; seven rows were returned, but this does not establish absence of other matching functions beyond the returned scope without a separate count.
- This capture contains definitions, not function ACLs, owner/volatility/configuration, or a complete dependency graph. Those are separate evidence dimensions.
- Reconcile all seven exact definitions and signatures with the candidate migration before proposing any SQL delta.
- No candidate SQL changes, production writes, admin provisioning, or deployment were performed.
