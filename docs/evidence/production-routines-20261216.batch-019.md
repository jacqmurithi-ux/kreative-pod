# Production routine definitions — batch 019

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas ordered schema/name/identity arguments; LIMIT 5 OFFSET 90.
- Catalog inventory previously counted 166.

## 1. public.kit_record_movement(p_kit_item_id uuid, p_action text, p_quantity integer, p_from_person uuid, p_to_person uuid, p_fixture_id uuid, p_movement_date date, p_notes text)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.kit_record_movement(p_kit_item_id uuid,p_action text,p_quantity integer,p_from_person uuid DEFAULT NULL::uuid,p_to_person uuid DEFAULT NULL::uuid,p_fixture_id uuid DEFAULT NULL::uuid,p_movement_date date DEFAULT CURRENT_DATE,p_notes text DEFAULT NULL::text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_item public.kit_items%rowtype; v_id uuid; v_coach boolean:=coalesce(private.kit_is_coach(),false); v_manager boolean:=coalesce(private.kit_can_manage(),false);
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
 values(p_kit_item_id,p_action,p_quantity,p_from_person,p_to_person,p_fixture_id,coalesce(p_movement_date,current_date),auth.uid(),p_notes) returning id into v_id;
 if p_action='issued' then update public.kit_items set quantity_usable=quantity_usable-p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='returned' then update public.kit_items set quantity_usable=quantity_usable+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='lost' then update public.kit_items set quantity_usable=quantity_usable-p_quantity,quantity_missing=quantity_missing+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='damaged' then update public.kit_items set quantity_usable=quantity_usable-p_quantity,quantity_damaged=quantity_damaged+p_quantity,status='needs_repair',updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='repaired' then
  if v_item.quantity_damaged<p_quantity then raise exception 'Repair quantity exceeds damaged stock'; end if;
  update public.kit_items set quantity_damaged=quantity_damaged-p_quantity,quantity_usable=quantity_usable+p_quantity,status=case when status='needs_repair' then 'fair' else status end,updated_by=auth.uid() where id=p_kit_item_id;
 elsif p_action='replaced' then update public.kit_items set quantity_total=quantity_total+p_quantity,quantity_usable=quantity_usable+p_quantity,updated_by=auth.uid() where id=p_kit_item_id;
 end if;
 return v_id;
end; $function$
```

## 2. public.media_can_manage()
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.media_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and (public.media_is_current_user_platform_admin() or 'media_team'=any(private.current_club_roles()))
$function$
```

## 3. public.media_get_share_options(_table text, _record_id uuid)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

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

## 4. public.media_get_workspace()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.media_get_workspace()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team or Platform Admin access required'; end if;
 return jsonb_build_object('is_platform_admin',public.media_is_current_user_platform_admin(),'roles',to_jsonb(private.current_club_roles()),
 'posts',coalesce((select jsonb_agg(to_jsonb(p) order by p.planned_for nulls last,p.updated_at desc) from public.social_posts p),'[]'::jsonb),
 'photos',coalesce((select jsonb_agg(to_jsonb(g) order by g.order_index,g.photo_date desc,g.created_at desc) from public.fan_gallery g),'[]'::jsonb));
end $function$
```

## 5. public.media_is_current_user_platform_admin()
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.media_is_current_user_platform_admin()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and private.is_active_platform_admin(auth.uid())
$function$
```

## Notes
This batch spans kit inventory/movement and media/sponsor workspace functions. The function's source body is catalog evidence only; do not execute it as part of extraction. Raw ACLs do not prove effective access. No production writes, grants, revokes or candidate migrations were executed.
