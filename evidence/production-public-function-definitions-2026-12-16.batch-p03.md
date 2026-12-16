# Production public function definitions — batch P03 (offset 24)

PostgreSQL 17.11; read-only catalogue extraction 2026-12-16. Eight rows returned ordered by proname/OID. All owner postgres; proleakproof=false, proisstrict=false, proparallel='u', proconfig={search_path=""}.

Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 24;
```

## Metadata

| OID | Routine | Identity arguments | Security | Volatility | Raw proacl |
|---:|---|---|---|---|---|
| 18519 | homepage_hero_expire_from_workspace | _slide_id uuid | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18518 | homepage_hero_expired_paths | — | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18626 | homepage_hero_is_current_user_platform_admin | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18517 | homepage_hero_remove | _slide_id uuid | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18516 | homepage_hero_save | _slide_id uuid, _image_path text, _caption text, _link_url text, _alt_text text, _ends_at timestamp with time zone, _order_index integer | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21123 | install_report | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 20726 | kit_get_fixtures | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 20727 | kit_get_people | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |

## Exact definitions

### OID 18519 — public.homepage_hero_expire_from_workspace
```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_expire_from_workspace(_slide_id uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v public.homepage_hero_slides%rowtype;
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 select * into v from public.homepage_hero_slides where id=_slide_id and ends_at is not null and ends_at<=now() for update;
 if not found then return false; end if;
 insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v.id,v.caption,'expired');
 delete from public.homepage_hero_slides where id=v.id; return true;
end
$function$
```

### OID 18518 — public.homepage_hero_expired_paths
```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_expired_paths()
 RETURNS TABLE(slide_id uuid,image_path text,caption text)
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 return query select s.id,s.image_path,s.caption from public.homepage_hero_slides s
 where s.ends_at is not null and s.ends_at<=now() order by s.ends_at;
end
$function$
```

### OID 18626 — public.homepage_hero_is_current_user_platform_admin
```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_is_current_user_platform_admin()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ select auth.uid() is not null and private.is_active_platform_admin(auth.uid()) $function$
```

### OID 18517 — public.homepage_hero_remove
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

### OID 18516 — public.homepage_hero_save
```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_save(_slide_id uuid,_image_path text,_caption text,_link_url text,_alt_text text,_ends_at timestamptz,_order_index integer)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_id uuid; v_old public.homepage_hero_slides%rowtype; v_count integer; v_action text;
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 if length(btrim(coalesce(_caption,''))) not between 1 and 180 then raise exception 'Caption must be 1–180 characters'; end if;
 if length(btrim(coalesce(_alt_text,''))) not between 5 and 300 then raise exception 'Descriptive alt text is required'; end if;
 if _image_path is null or length(_image_path)>1000 then raise exception 'Invalid image path'; end if;
 if _link_url is not null and (length(_link_url)>2000 or _link_url~'[[:cntrl:]]' or position(chr(92) in _link_url)>0 or _link_url !~* '^(https?://|/[^/])') then
  raise exception 'Link must be a safe HTTP(S) URL or internal path'; end if;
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
  v_action:=case when v_old.image_path=_image_path and v_old.caption=btrim(_caption)
   and v_old.link_url is not distinct from nullif(btrim(_link_url),'') and v_old.alt_text=btrim(_alt_text)
   and v_old.ends_at is not distinct from _ends_at and v_old.order_index is distinct from _order_index then 'reordered' else 'updated' end;
  update public.homepage_hero_slides set image_path=_image_path,caption=btrim(_caption),link_url=nullif(btrim(_link_url),''),
   alt_text=btrim(_alt_text),ends_at=_ends_at,order_index=_order_index,updated_by=auth.uid(),updated_at=now()
   where id=_slide_id returning id into v_id;
  insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v_id,btrim(_caption),v_action);
 end if;
 return v_id;
end
$function$
```

### OID 21123 — public.install_report
```sql
CREATE OR REPLACE FUNCTION public.install_report()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_today date:=(now() at time zone 'Africa/Nairobi')::date; v_result jsonb;
begin
 if auth.uid() is null or not private.is_active_platform_admin(auth.uid()) then raise exception 'Platform Admin access required' using errcode='42501'; end if;
 with daily as (
  select d::date as install_date,count(e.id) filter(where e.event_type='install')::integer as installs
  from generate_series(v_today-29,v_today,interval '1 day') d
  left join private.analytics_events e on e.event_type='install' and (e.created_at at time zone 'Africa/Nairobi')::date=d::date group by d::date
 ), series as (
  select install_date,installs,sum(installs) over(order by install_date)::integer as cumulative_30d from daily
 ), totals as (
  select count(*) filter(where event_type='install')::integer as total_installs,
   count(*) filter(where event_type='install' and (created_at at time zone 'Africa/Nairobi')::date=v_today)::integer as installs_today,
   count(*) filter(where event_type='install' and created_at>=now()-interval '7 days')::integer as installs_7d,
   count(*) filter(where event_type='install' and created_at>=now()-interval '30 days')::integer as installs_30d,
   count(distinct visitor_id) filter(where event_type='app_open' and created_at>=now()-interval '30 days')::integer as active_installs_30d,
   count(*) filter(where event_type='install_prompt_shown' and created_at>=now()-interval '30 days')::integer as prompts_shown_30d,
   count(*) filter(where event_type='install_prompt_accepted' and created_at>=now()-interval '30 days')::integer as prompts_accepted_30d
  from private.analytics_events
 )
 select jsonb_build_object('total_installs',total_installs,'installs_today',installs_today,'installs_7d',installs_7d,'installs_30d',installs_30d,
  'active_installs_30d',active_installs_30d,'prompts_shown_30d',prompts_shown_30d,'prompts_accepted_30d',prompts_accepted_30d,
  'acceptance_rate_30d',case when prompts_shown_30d=0 then 0 else round(100.0*prompts_accepted_30d/prompts_shown_30d,1) end,
  'daily',coalesce((select jsonb_agg(jsonb_build_object('date',to_char(install_date,'YYYY-MM-DD'),'installs',installs,'cumulative_30d',cumulative_30d) order by install_date) from series),'[]'::jsonb))
 into v_result from totals;
 return v_result;
end;
$function$
```

### OID 20726 — public.kit_get_fixtures
```sql
CREATE OR REPLACE FUNCTION public.kit_get_fixtures()
 RETURNS TABLE(fixture_id uuid,opponent text,match_date text,match_type text,match_status text)
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not coalesce(private.kit_can_read(),false) then raise exception 'Not authorized'; end if;
 return query select c.id,coalesce(c.data->>'opponent','Fixture'),coalesce(c.data->>'match_date',''),
  coalesce(c.data->>'match_type',c.data->>'is_home',''),coalesce(c.data->>'match_status',c.data->>'status','')
 from private.club_records c where c.record_type='fixture' and lower(coalesce(c.data->>'match_type',c.data->>'is_home','')) in('home','true','yes')
 order by c.data->>'match_date' desc;
end;
$function$
```

### OID 20727 — public.kit_get_people
```sql
CREATE OR REPLACE FUNCTION public.kit_get_people()
 RETURNS TABLE(user_id uuid,display_name text,roles text[],is_kit_manager boolean)
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not coalesce(private.kit_can_read(),false) then raise exception 'Not authorized'; end if;
 return query select p.user_id,coalesce(nullif(p.display_name,''),'Club member'),
  coalesce(array_agg(distinct ra.role_key) filter(where ra.role_key is not null and ra.active),array[]::text[]),
  exists(select 1 from public.kit_managers km where km.user_id=p.user_id)
 from private.user_profiles p left join private.role_assignments ra on ra.user_id=p.user_id
 group by p.user_id,p.display_name order by p.display_name;
end;
$function$
```

## Capture limitations
Offset 24 is complete for this eight-row response. Curated transcription only; reconcile against authorized client-side pg_dump. Public count 108; continue offsets 32 through 104 in eight-row pages.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
