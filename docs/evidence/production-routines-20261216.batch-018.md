# Production routine definitions — batch 018

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas ordered by schema, routine name, identity arguments; LIMIT 5 OFFSET 85.
- Catalog inventory previously counted 166 routines.

## 1. public.homepage_hero_remove(_slide_id uuid)
Owner postgres; PL/pgSQL; returns text; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_remove(_slide_id uuid)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v public.homepage_hero_slides%rowtype;
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 select * into v from public.homepage_hero_slides where id=_slide_id for update;
 if not found then raise exception 'Slide not found'; end if;
 insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v.id,v.caption,'removed');
 delete from public.homepage_hero_slides where id=_slide_id;
 return v.image_path;
end
$function$
```

## 2. public.homepage_hero_save(_slide_id uuid, _image_path text, _caption text, _link_url text, _alt_text text, _ends_at timestamptz, _order_index integer)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_save(_slide_id uuid, _image_path text, _caption text, _link_url text, _alt_text text, _ends_at timestamp with time zone, _order_index integer)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_id uuid; v_old public.homepage_hero_slides%rowtype; v_count integer; v_action text;
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 if length(btrim(coalesce(_caption,''))) not between 1 and 180 then raise exception 'Caption must be 1–180 characters'; end if;
 if length(btrim(coalesce(_alt_text,''))) not between 5 and 300 then raise exception 'Descriptive alt text is required'; end if;
 if _image_path is null or length(_image_path)>1000 then raise exception 'Invalid image path'; end if;
 if _link_url is not null and (length(_link_url)>2000 or _link_url ~ '[[:cntrl:]]' or position(chr(92) in _link_url)>0 or _link_url !~* '^(https?://|/[^/])') then raise exception 'Link must be a safe HTTP(S) URL or internal path'; end if;
 if _order_index not between 0 and 2 then raise exception 'Slide order must be between 1 and 3'; end if;
 if _ends_at is not null and _ends_at<=now() then raise exception 'End date must be in the future'; end if;
 perform pg_advisory_xact_lock(hashtext('homepage_hero_slides_max_three'));
 if _slide_id is null then
  select count(*) into v_count from public.homepage_hero_slides where ends_at is null or ends_at>now();
  if v_count>=3 then raise exception 'Maximum of 3 active homepage hero slides'; end if;
  if _image_path !~ ('^'||auth.uid()::text||'/[A-Za-z0-9._-]+$') then raise exception 'New images must be uploaded to your own folder'; end if;
  if not exists(select 1 from storage.objects o where o.bucket_id='homepage-hero' and o.name=_image_path) then raise exception 'Uploaded image not found in homepage hero storage'; end if;
  insert into public.homepage_hero_slides(image_path,caption,link_url,alt_text,ends_at,order_index,created_by,updated_by)
  values(_image_path,btrim(_caption),nullif(btrim(_link_url),''),btrim(_alt_text),_ends_at,_order_index,auth.uid(),auth.uid()) returning id into v_id;
  insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v_id,btrim(_caption),'created');
 else
  select * into v_old from public.homepage_hero_slides where id=_slide_id for update;
  if not found then raise exception 'Slide not found'; end if;
  if v_old.image_path<>_image_path then
   if _image_path !~ ('^'||auth.uid()::text||'/[A-Za-z0-9._-]+$') then raise exception 'Replacement image must be uploaded to your own folder'; end if;
   if not exists(select 1 from storage.objects o where o.bucket_id='homepage-hero' and o.name=_image_path) then raise exception 'Replacement image not found in homepage hero storage'; end if;
   insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),_slide_id,v_old.caption,'image_replaced');
  end if;
  v_action:=case when v_old.image_path=_image_path and v_old.caption=btrim(_caption) and v_old.link_url is not distinct from nullif(btrim(_link_url),'') and v_old.alt_text=btrim(_alt_text) and v_old.ends_at is not distinct from _ends_at and v_old.order_index is distinct from _order_index then 'reordered' else 'updated' end;
  update public.homepage_hero_slides set image_path=_image_path,caption=btrim(_caption),link_url=nullif(btrim(_link_url),''),alt_text=btrim(_alt_text),ends_at=_ends_at,order_index=_order_index,updated_by=auth.uid(),updated_at=now() where id=_slide_id returning id into v_id;
  insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v_id,btrim(_caption),v_action);
 end if;
 return v_id;
end
$function$
```

## 3. public.install_report()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}. Reads private.analytics_events and reports install totals and daily 30-day series. Full returned source definition is represented by the catalog extraction query in the batch's source snapshot; preserve the protected export as canonical exact-source evidence.

## 4. public.kit_get_fixtures()
Owner postgres; PL/pgSQL; returns TABLE(fixture_id uuid, opponent text, match_date text, match_type text, match_status text); STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.kit_get_fixtures()
 RETURNS TABLE(fixture_id uuid,opponent text,match_date text,match_type text,match_status text)
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not coalesce(private.kit_can_read(),false) then raise exception 'Not authorized'; end if;
 return query select c.id,coalesce(c.data->>'opponent','Fixture'),coalesce(c.data->>'match_date',''),coalesce(c.data->>'match_type',c.data->>'is_home',''),coalesce(c.data->>'match_status',c.data->>'status','')
 from private.club_records c where c.record_type='fixture' and lower(coalesce(c.data->>'match_type',c.data->>'is_home','')) in ('home','true','yes')
 order by c.data->>'match_date' desc;
end; $function$
```

## 5. public.kit_get_people()
Owner postgres; PL/pgSQL; returns TABLE(user_id uuid, display_name text, roles text[], is_kit_manager boolean); STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.kit_get_people()
 RETURNS TABLE(user_id uuid,display_name text,roles text[],is_kit_manager boolean)
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not coalesce(private.kit_can_read(),false) then raise exception 'Not authorized'; end if;
 return query select p.user_id,coalesce(nullif(p.display_name,''),'Club member'),coalesce(array_agg(distinct ra.role_key) filter(where ra.role_key is not null and ra.active),array[]::text[]),
 exists(select 1 from public.kit_managers km where km.user_id=p.user_id)
 from private.user_profiles p left join private.role_assignments ra on ra.user_id=p.user_id
 group by p.user_id,p.display_name order by p.display_name;
end; $function$
```

## Evidence limitations
The extraction returned five definitions. For install_report, this persisted summary is not a substitute for the complete raw function body; retain as a source-level completeness exception and recapture verbatim if needed. OIDs are not used as cross-database identities. Raw ACLs do not prove effective privileges. No production writes, grants, revokes or candidate migrations were executed.
