# Production function evidence — batch 05 (2026-12-15)

Status: PARTIAL, READ-ONLY CATALOGUE CAPTURE. This file contains exact definitions returned by production for the final two functions in the seven-function marketplace function inventory.

Project: `owvvimydkjsjlrmnzvdi`
Both functions: owner postgres; SECURITY DEFINER true; configured search_path empty; ACL postgres EXECUTE and authenticated EXECUTE, neither grantable.

## private.kp_review_creator_application(uuid, text, text, text) RETURNS jsonb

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

## private.kp_submit_product_for_review(uuid) RETURNS jsonb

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

## Limitations
This completes the seven named marketplace function definitions captured in separate batches, but does not constitute a full function inventory across dependent schemas. Sequence ownership/effective privileges, complete default ACLs, all dependencies, and exact relation/index/constraint/policy/trigger exports remain outstanding. No production writes or candidate SQL changes were made.
