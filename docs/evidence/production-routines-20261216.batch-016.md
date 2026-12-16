# Production routine definitions — batch 016

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 75.
- Page size 5; catalog inventory previously counted 166.

## 1. public.coach_set_publication_status(_record_id uuid, _new_status text, _reason text)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.coach_set_publication_status(_record_id uuid, _new_status text, _reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; oldrow private.coach_records%rowtype; over boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles(); over:=adm or 'chairman'=any(r);
 if not over then raise exception 'Only Chairman or Platform Admin can approve or change Coach publication status'; end if;
 if _new_status not in ('approved','draft','archived') then raise exception 'Invalid publication status'; end if;
 if _reason is null or length(btrim(_reason))<3 or length(_reason)>1000 then raise exception 'Reason of 3 to 1000 characters required'; end if;
 select * into oldrow from private.coach_records where id=_record_id for update;
 if not found then raise exception 'Coach record not found'; end if;
 update private.coach_records set publication_status=_new_status,approved_by=case when _new_status='approved' then auth.uid() else null end,approved_at=case when _new_status='approved' then now() else null end,updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(auth.uid(),_record_id,'coach_'||oldrow.section_key,'admin_override_publication_'||_new_status,oldrow.data,oldrow.data,oldrow.publication_status,_new_status,true,btrim(_reason));
 return true;
end $function$
```

## 2. public.get_my_access_status()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.get_my_access_status()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_uid uuid:=auth.uid(); v_status text; v_email_verified boolean; v_role text; v_is_admin boolean;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select u.email_confirmed_at is not null,aa.status,ra.role_key,(private.is_active_platform_admin(v_uid) and u.email_confirmed_at is not null)
 into v_email_verified,v_status,v_role,v_is_admin
 from auth.users u left join private.account_access aa on aa.user_id=u.id
 left join private.role_assignments ra on ra.user_id=u.id and ra.active where u.id=v_uid;
 if not found then raise exception 'Account not found' using errcode='P0002'; end if;
 return pg_catalog.jsonb_build_object('email_verified',coalesce(v_email_verified,false),
 'status',case when coalesce(v_is_admin,false) then 'platform_admin' else coalesce(v_status,'pending') end,
 'platform_admin',coalesce(v_is_admin,false),
 'role',case when coalesce(v_is_admin,false) then 'platform_admin' when v_status='approved' and v_email_verified then v_role else null end,
 'access_granted',coalesce(v_is_admin,false) or coalesce(v_status='approved' and v_email_verified and v_role is not null,false));
end;
$function$
```

## 3. public.get_published_club_content()
Owner postgres; SQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.get_published_club_content()
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'record_type',r.record_type,
 'data',case r.record_type
 when 'player' then jsonb_strip_nulls(jsonb_build_object('name',r.data->'name','position',r.data->'position','bio',r.data->'bio','squad_number',r.data->'squad_number'))
 when 'fixture' then jsonb_strip_nulls(jsonb_build_object('opponent',r.data->'opponent','match_date',r.data->'match_date','venue',r.data->'venue','result',r.data->'result'))
 when 'news' then jsonb_strip_nulls(jsonb_build_object('title',r.data->'title','summary',r.data->'summary','body',r.data->'body','category',r.data->'category'))
 when 'sponsor' then jsonb_strip_nulls(jsonb_build_object('name',r.data->'name','support_type',r.data->'support_type','details',r.data->'details','website',r.data->'website'))
 when 'activity' then jsonb_strip_nulls(jsonb_build_object('title',r.data->'title','date',r.data->'date','location',r.data->'location','details',r.data->'details')) end,
 'approved_at',r.approved_at) order by r.approved_at desc),'[]'::jsonb)
from private.club_records r where r.publication_status='approved' and r.record_type in('player','fixture','news','sponsor','activity')
$function$
```

## 4. public.home_attendance_get_report()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.home_attendance_get_report()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare roles text[]:=private.current_club_roles(); adm boolean:=private.is_active_platform_admin(auth.uid());
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 if not adm and not (roles && array['secretary','team_manager','chairman','vice_chairman','treasurer','sponsor_lead','media_team','coach']::text[]) then raise exception 'Home attendance report access denied' using errcode='42501'; end if;
 return jsonb_build_object('fixtures',coalesce((
  select jsonb_agg(jsonb_build_object('fixture_id',c.id,'match_date',c.data->>'match_date','opponent',c.data->>'opponent','competition',c.data->>'competition','venue',c.data->>'venue','match_status',coalesce(c.data->>'match_status',c.data->>'status'),'attendance_count',a.attendance_count,'notes',a.notes,'recorded_at',a.recorded_at,'updated_at',a.updated_at) order by nullif(c.data->>'match_date','')::date desc)
  from private.club_records c left join public.match_attendance a on a.fixture_id=c.id
  where c.record_type='fixture' and (lower(coalesce(c.data->>'match_type','')) in ('home','home match') or lower(coalesce(c.data->>'is_home','false')) in ('true','1','yes'))
  and lower(coalesce(c.data->>'match_status',c.data->>'status',''))='completed'),'[]'::jsonb),
 'monthly',coalesce((select jsonb_agg(to_jsonb(m) order by m.month desc) from private.home_attendance_monthly m),'[]'::jsonb));
end;
$function$
```

## 5. public.homepage_hero_can_manage()
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and (public.homepage_hero_is_current_user_platform_admin() or 'media_team'=any(private.current_club_roles()))
$function$
```

## Notes
This batch covers production club administration, attendance, content and homepage authorization routines. Raw ACL is not a substitute for effective privilege/default ACL analysis. No production writes, grants, revokes or candidate migrations were executed.
