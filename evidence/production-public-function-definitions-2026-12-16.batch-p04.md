# Production public function definitions — batch P04 (offset 32)

PostgreSQL 17.11; read-only catalogue extraction 2026-12-16. Eight records returned ordered by proname/OID. All owner postgres; proleakproof=false, proisstrict=false, proparallel='u', proconfig={search_path=""}.

Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 32;
```

## Metadata

| OID | Routine | Identity arguments | Security | Volatility | Raw proacl |
|---:|---|---|---|---|---|
| 20732 | kit_record_movement | p_kit_item_id uuid, p_action text, p_quantity integer, p_from_person uuid, p_to_person uuid, p_fixture_id uuid, p_movement_date date, p_notes text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18445 | media_can_manage | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 19555 | media_get_share_options | _table text, _record_id uuid | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18454 | media_get_workspace | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18624 | media_is_current_user_platform_admin | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18461 | media_remove_fan_photo | _record_id uuid, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18460 | media_reorder_fan_photos | _ids uuid[], _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18458 | media_save_fan_photo | _record_id uuid, _image_path text, _caption text, _fixture_url text, _photo_date date, _alt_text text, _identifiable_children boolean, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |

## Exact definitions

### OID 20732 — public.kit_record_movement
```sql
CREATE OR REPLACE FUNCTION public.kit_record_movement(p_kit_item_id uuid, p_action text, p_quantity integer, p_from_person uuid DEFAULT NULL::uuid, p_to_person uuid DEFAULT NULL::uuid, p_fixture_id uuid DEFAULT NULL::uuid, p_movement_date date DEFAULT CURRENT_DATE, p_notes text DEFAULT NULL::text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_item public.kit_items%rowtype;
declare v_id uuid;
declare v_coach boolean:=coalesce(private.kit_is_coach(),false);
declare v_manager boolean:=coalesce(private.kit_can_manage(),false);
begin
 if auth.uid() is null or not coalesce(private.kit_is_writer(),false) then raise exception 'You cannot record kit movements'; end if;
 if p_quantity is null or p_quantity<1 then raise exception 'Quantity must be a positive whole number'; end if;
 if p_action not in ('issued','returned','lost','damaged','repaired','replaced') then raise exception 'Invalid movement action'; end if;
 if p_action='replaced' and not v_manager then raise exception 'Only kit managers can record replacement stock'; end if;
 select * into v_item from public.kit_items where id=p_kit_item_id for update;
 if not found then raise exception 'Kit item not found'; end if;
 if p_action in ('issued','lost','damaged') and v_item.quantity_usable<p_quantity then raise exception 'Not enough usable quantity'; end if;
 if p_action='returned' and v_item.quantity_usable+p_quantity+v_item.quantity_damaged+v_item.quantity_missing>v_item.quantity_total then raise exception 'Return quantity exceeds available total'; end if;
 if p_action='lost' and v_item.quantity_missing+p_quantity+v_item.quantity_damaged+v_item.quantity_usable-p_quantity>v_item.quantity_total then raise exception 'Missing quantity exceeds total'; end if;
 if p_action='damaged' and v_item.quantity_damaged+p_quantity+v_item.quantity_missing+v_item.quantity_usable-p_quantity>v_item.quantity_total then raise exception 'Damaged quantity exceeds total'; end if;
 perform set_config('app.kit_manual_movement','true',true);
 insert into public.kit_movements(kit_item_id,action,quantity,from_person,to_person,fixture_id,movement_date,recorded_by,notes)
 values(p_kit_item_id,p_action,p_quantity,p_from_person,p_to_person,p_fixture_id,coalesce(p_movement_date,current_date),auth.uid(),p_notes)
 returning id into v_id;
 if p_action='issued' then
  update public.kit_items set quantity_usable=quantity_usable-p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='returned' then
  update public.kit_items set quantity_usable=quantity_usable+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='lost' then
  update public.kit_items set quantity_usable=quantity_usable-p_quantity,quantity_missing=quantity_missing+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='damaged' then
  update public.kit_items set quantity_usable=quantity_usable-p_quantity,quantity_damaged=quantity_damaged+p_quantity,status='needs_repair',updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='repaired' then
  if v_item.quantity_damaged<p_quantity then raise exception 'Repair quantity exceeds damaged stock'; end if;
  update public.kit_items set quantity_damaged=quantity_damaged-p_quantity,quantity_usable=quantity_usable+p_quantity,status=case when status='needs_repair' then 'fair' else status end,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='replaced' then
  update public.kit_items set quantity_total=quantity_total+p_quantity,quantity_usable=quantity_usable+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 end if;
 return v_id;
end; $function$
```

### OID 18445 — public.media_can_manage
```sql
CREATE OR REPLACE FUNCTION public.media_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and (
 public.media_is_current_user_platform_admin()
 or 'media_team'=any(private.current_club_roles()))
$function$
```

### OID 19555 — public.media_get_share_options
```sql
CREATE OR REPLACE FUNCTION public.media_get_share_options(_table text,_record_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; admin boolean; v_old jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not(admin or 'chairman'=any(r) or 'media_team'=any(r)) then raise exception 'Media Team, Chairman or admin required' using errcode='42501'; end if;
 if _table not in ('social_posts','fan_gallery') then raise exception 'Unsupported media type'; end if;
 if _table='social_posts' then select to_jsonb(p) into v_old from public.social_posts p where p.id=_record_id;
 else select to_jsonb(p) into v_old from public.fan_gallery p where p.id=_record_id; end if;
 if v_old is null then raise exception 'Media record not found'; end if;
 if not admin and not('chairman'=any(r) or 'media_team'=any(r) or (v_old->>'created_by')::uuid=auth.uid()) then raise exception 'Media Team or authorised club lead required' using errcode='42501'; end if;
 return jsonb_build_object(
  'sponsors',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'name',c.data->>'name') order by c.data->>'name') from private.club_records c where c.record_type='sponsor' and c.publication_status='approved'),'[]'::jsonb),
  'selected',coalesce((select jsonb_agg(sh.sponsor_record_id) from private.sponsor_media_shares sh where sh.media_table=_table and sh.media_record_id=_record_id),'[]'::jsonb));
end $function$
```

### OID 18454 — public.media_get_workspace
```sql
CREATE OR REPLACE FUNCTION public.media_get_workspace()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team or Platform Admin access required'; end if;
 return jsonb_build_object(
  'is_platform_admin',public.media_is_current_user_platform_admin(),
  'roles',to_jsonb(private.current_club_roles()),
  'posts',coalesce((select jsonb_agg(to_jsonb(p) order by p.planned_for nulls last,p.updated_at desc) from public.social_posts p),'[]'::jsonb),
  'photos',coalesce((select jsonb_agg(to_jsonb(g) order by g.order_index,g.photo_date desc,g.created_at desc) from public.fan_gallery g),'[]'::jsonb));
end $function$
```

### OID 18624 — public.media_is_current_user_platform_admin
```sql
CREATE OR REPLACE FUNCTION public.media_is_current_user_platform_admin()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ select auth.uid() is not null and private.is_active_platform_admin(auth.uid()) $function$
```

### OID 18461 — public.media_remove_fan_photo
```sql
CREATE OR REPLACE FUNCTION public.media_remove_fan_photo(_record_id uuid,_reason text)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.fan_gallery%rowtype; v_override boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 select * into v_old from public.fan_gallery where id=_record_id for update;
 if not found then raise exception 'Fan photo not found'; end if;
 v_admin:=public.media_is_current_user_platform_admin(); v_override:=v_admin and v_old.created_by<>auth.uid();
 if v_override and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Administrator override reason required'; end if;
 insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data)
 values(auth.uid(),_record_id,'fan_gallery','removed',nullif(btrim(_reason),''),v_override,to_jsonb(v_old));
 delete from public.fan_gallery where id=_record_id; return v_old.image_path;
end $function$
```

### OID 18460 — public.media_reorder_fan_photos
```sql
CREATE OR REPLACE FUNCTION public.media_reorder_fan_photos(_ids uuid[],_reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_id uuid; v_idx integer; v_old integer;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 if coalesce(array_length(_ids,1),0)=0 or array_length(_ids,1)<>(select count(*) from public.fan_gallery)
 or (select count(distinct x) from unnest(_ids) x)<>array_length(_ids,1) then raise exception 'Photo order must include every gallery photo exactly once'; end if;
 v_admin:=public.media_is_current_user_platform_admin();
 if v_admin and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Administrator override reason required'; end if;
 for v_id,v_idx in select x.id,(x.ordinality-1)::integer from unnest(_ids) with ordinality as x(id,ordinality) loop
  select order_index into v_old from public.fan_gallery where id=v_id for update;
  if not found then raise exception 'Photo order contains an unknown record'; end if;
  update public.fan_gallery set order_index=v_idx,updated_by=auth.uid(),updated_at=now() where id=v_id;
  insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
  values(auth.uid(),v_id,'fan_gallery','reordered',nullif(btrim(_reason),''),v_admin,jsonb_build_object('order_index',v_old),jsonb_build_object('order_index',v_idx));
 end loop;
 return true;
end $function$
```

### OID 18458 — public.media_save_fan_photo
```sql
CREATE OR REPLACE FUNCTION public.media_save_fan_photo(_record_id uuid,_image_path text,_caption text,_fixture_url text,_photo_date date,_alt_text text,_identifiable_children boolean,_reason text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.fan_gallery%rowtype; v_id uuid; v_override boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 if _image_path is null or length(btrim(_image_path))<5 or _photo_date is null or length(btrim(coalesce(_alt_text,''))) not between 5 and 300 then raise exception 'Image, date and descriptive alt text are required'; end if;
 if split_part(_image_path,'/',1)='' or _image_path like '/%' or _image_path like '%..%' then raise exception 'Invalid storage path'; end if;
 if not exists(select 1 from storage.objects o where o.bucket_id='fans-gallery' and o.name=_image_path) then raise exception 'Uploaded photo must exist in the Fans Gallery bucket'; end if;
 if _caption is not null and length(_caption)>1000 then raise exception 'Caption too long'; end if;
 if _fixture_url is not null and length(_fixture_url)>2000 then raise exception 'Fixture link too long'; end if;
 v_admin:=public.media_is_current_user_platform_admin();
 if _record_id is null then
  if split_part(_image_path,'/',1)<>auth.uid()::text then raise exception 'New photos must be uploaded to your own folder'; end if;
  insert into public.fan_gallery(image_path,caption,fixture_url,photo_date,alt_text,identifiable_children,created_by,updated_by)
  values(_image_path,nullif(btrim(_caption),''),nullif(btrim(_fixture_url),''),_photo_date,btrim(_alt_text),coalesce(_identifiable_children,false),auth.uid(),auth.uid()) returning id into v_id;
  insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,new_data)
  values(auth.uid(),v_id,'fan_gallery','created',jsonb_build_object('image_path',_image_path,'photo_date',_photo_date,'identifiable_children',_identifiable_children));
 else
  select * into v_old from public.fan_gallery where id=_record_id for update;
  if not found then raise exception 'Fan photo not found'; end if;
  v_override:=v_admin and v_old.created_by<>auth.uid();
  if v_old.identifiable_children and not coalesce(_identifiable_children,false) then
   if not v_admin then raise exception 'Only Platform Admin may clear an identifiable-children flag'; end if;
   if length(btrim(coalesce(_reason,'')))<3 then raise exception 'Reason required to clear identifiable-children flag'; end if;
   v_override:=true;
  end if;
  if _image_path<>v_old.image_path and split_part(_image_path,'/',1)<>auth.uid()::text then raise exception 'Replacement uploads must be in your own folder'; end if;
  if v_override and (length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000) then raise exception 'Administrator override reason (3–1000 characters) required'; end if;
  update public.fan_gallery set image_path=_image_path,caption=nullif(btrim(_caption),''),fixture_url=nullif(btrim(_fixture_url),''),photo_date=_photo_date,
   alt_text=btrim(_alt_text),identifiable_children=coalesce(_identifiable_children,false),consent_confirmed=false,child_consent_confirmed=false,
   status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now()
  where id=_record_id returning id into v_id;
  insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
  values(auth.uid(),v_id,'fan_gallery',case when v_override then 'admin_override_updated' else 'updated_reset_to_draft' end,
   nullif(btrim(_reason),''),v_override,to_jsonb(v_old),jsonb_build_object('image_path',_image_path,'caption',_caption,'fixture_url',_fixture_url,'photo_date',_photo_date,'alt_text',_alt_text,'identifiable_children',_identifiable_children));
 end if;
 return v_id;
end $function$
```

## Capture limitations
Offset 32 returned eight rows. The definition text is connector output persisted as a readable transcription; it is not a byte-preserving dump. Compare it with authorized client-side pg_dump. Continue offsets 40 through 104, then verify exact total count.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
