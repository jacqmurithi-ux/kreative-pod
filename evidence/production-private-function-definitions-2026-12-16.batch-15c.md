# Production private function source — batch 15C (offset 24)

Source: PostgreSQL 17.11 catalogue query, 2026-12-16. Exactly eight rows, ordered by name/OID.
Read-only capture. Full returned definitions are preserved below.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 24;
```

All owners postgres; all non-leakproof, non-strict, parallel unsafe; search_path empty.

### OID 22190 — private.kp_is_marketplace_admin()
SECURITY DEFINER, STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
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

### OID 22326 — private.kp_review_creator_application(uuid,text,text,text)
SECURITY DEFINER, VOLATILE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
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
  select * into v_app from public.kp_creator_applications where id=p_application_id for update;
  if not found then raise exception 'application not found' using errcode='P0002'; end if;
  if v_app.status not in ('submitted','under_review') then raise exception 'application is not reviewable' using errcode='55000'; end if;
  if p_decision='approved' then
    if p_creator_slug is null then raise exception 'creator slug required for approval' using errcode='22023'; end if;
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

### OID 22335 — private.kp_review_product(uuid,text,text)
SECURITY DEFINER, VOLATILE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.kp_review_product(p_product_id uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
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

### OID 22334 — private.kp_submit_product_for_review(uuid)
SECURITY DEFINER, VOLATILE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.kp_submit_product_for_review(p_product_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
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

### OID 17761 — private.on_auth_user_created()
SECURITY DEFINER, VOLATILE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.on_auth_user_created()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_name text;
begin
 v_name := pg_catalog.left(pg_catalog.btrim(coalesce(new.raw_user_meta_data ->> 'display_name',new.raw_user_meta_data ->> 'full_name','Member')),120);
 if v_name = '' then v_name := 'Member'; end if;
 insert into private.user_profiles(user_id, display_name) values (new.id, v_name) on conflict (user_id) do nothing;
 insert into private.account_access(user_id, status) values (new.id, 'pending') on conflict (user_id) do nothing;
 return new;
end;
$function$
```

### OID 20739 — private.role_can_approve_record(text[],text)
SECURITY INVOKER, IMMUTABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.role_can_approve_record(_roles text[], _type text)
 RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO ''
AS $function$
 select coalesce(
   'chairman'=any(coalesce(_roles,array[]::text[]))
   or (
     not ('team_manager'=any(coalesce(_roles,array[]::text[])))
     and (
       'secretary'=any(coalesce(_roles,array[]::text[]))
       or (_type='news' and 'media_team'=any(coalesce(_roles,array[]::text[])))
       or (_type='sponsor' and 'sponsor_lead'=any(coalesce(_roles,array[]::text[])))
     )
   )
   or (_type in ('player','fixture','activity') and 'team_manager'=any(coalesce(_roles,array[]::text[]))),
   false
 );
$function$
```

### OID 17932 — private.role_can_manage_record(text[],text)
SECURITY INVOKER, IMMUTABLE; ACL `{postgres=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.role_can_manage_record(_roles text[], _type text)
 RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path TO ''
AS $function$
 select coalesce('chairman'=any(_roles) or
 (not ('team_manager'=any(_roles)) and ('secretary'=any(_roles) or (_type='news' and 'media_team'=any(_roles)) or (_type='sponsor' and 'sponsor_lead'=any(_roles)))) or
 (_type in('player','fixture','activity') and _roles && array['team_manager','coach']::text[]),false)
$function$
```

### OID 18318 — private.secretary_actor_can_manage()
SECURITY DEFINER, STABLE; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
```sql
CREATE OR REPLACE FUNCTION private.secretary_actor_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 select auth.uid() is not null and (
   private.is_active_platform_admin(auth.uid()) or
   'chairman' = any(private.current_club_roles()) or
   'secretary' = any(private.current_club_roles())
 )
$function$
```

## Capture limits
Eight records returned at offset 24. This artifact preserves the source as returned, including definitions. No statement of complete private-function pagination. No writes, grants/revokes, migrations, or candidate SQL execution.
Release NO-GO. PR #1 remains a draft.
