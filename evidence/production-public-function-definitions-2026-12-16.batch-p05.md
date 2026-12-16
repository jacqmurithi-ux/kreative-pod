# Production public function definitions — batch P05 (offset 40)

PostgreSQL 17.11; read-only catalogue extraction 2026-12-16. Eight records ordered by proname/OID. Owner postgres for all; proleakproof=false, proisstrict=false, proparallel='u', proconfig={search_path=""}.

Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 40;
```

## Metadata

| OID | Routine | Identity arguments | Security | Volatility | Raw proacl |
|---:|---|---|---|---|---|
| 18455 | media_save_social_post | _record_id uuid, _title text, _copy_text text, _channel text, _planned_for date, _post_url text, _status text, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18457 | media_save_social_stats | _record_id uuid, _reach bigint, _impressions bigint, _likes bigint, _comments bigint, _shares bigint, _saves bigint, _link_clicks bigint, _followers_gained bigint, _posted_at date, _post_url text, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18459 | media_set_fan_photo_status | _record_id uuid, _approved boolean, _consent_confirmed boolean, _identifiable_children boolean, _child_consent_confirmed boolean, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18456 | media_set_social_status | _record_id uuid, _new_status text, _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 19550 | media_set_sponsor_shares | _table text, _record_id uuid, _sponsor_record_ids uuid[], _reason text | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21122 | record_event | _event_type text, _visitor_id uuid, _source text | DEFINER | volatile | {postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18323 | secretary_find_player_duplicates | _name text, _date_of_birth date, _fkf_number text | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 18319 | secretary_get_workspace | — | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |

## Exact definitions

### OID 18455 — public.media_save_social_post
```sql
CREATE OR REPLACE FUNCTION public.media_save_social_post(_record_id uuid,_title text,_copy_text text,_channel text,_planned_for date,_post_url text,_status text,_reason text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.social_posts%rowtype; v_id uuid; v_override boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 if _title is null or length(btrim(_title)) not between 1 and 240 or coalesce(length(_copy_text),0)>10000 then raise exception 'Title or copy is invalid'; end if;
 if _channel not in ('Facebook','Instagram','X','TikTok','YouTube','WhatsApp channel') then raise exception 'Unsupported channel'; end if;
 if _status not in ('idea','drafted') then raise exception 'New or edited posts must be saved as idea or drafted'; end if;
 if _post_url is not null and length(_post_url)>2000 then raise exception 'Post link is too long'; end if;
 v_admin:=public.media_is_current_user_platform_admin();
 if _record_id is null then
  insert into public.social_posts(title,copy_text,channel,planned_for,post_url,status,created_by,updated_by)
  values(btrim(_title),coalesce(_copy_text,''),_channel,_planned_for,nullif(btrim(_post_url),''),_status,auth.uid(),auth.uid()) returning id into v_id;
  insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,new_data)
  values(auth.uid(),v_id,'social_post','created',jsonb_build_object('title',_title,'channel',_channel,'status',_status));
 else
  select * into v_old from public.social_posts where id=_record_id for update;
  if not found then raise exception 'Social post not found'; end if;
  v_override:=v_admin and v_old.created_by<>auth.uid();
  if v_override and (length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000) then raise exception 'Administrator override reason (3–1000 characters) required'; end if;
  update public.social_posts set title=btrim(_title),copy_text=coalesce(_copy_text,''),channel=_channel,planned_for=_planned_for,
   posted_at=null,post_url=nullif(btrim(_post_url),''),status=_status,approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now()
   where id=_record_id returning id into v_id;
  insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
  values(auth.uid(),v_id,'social_post',case when v_override then 'admin_override_updated' else 'updated_reset_to_draft' end,
   nullif(btrim(_reason),''),v_override,to_jsonb(v_old),jsonb_build_object('title',_title,'copy_text',_copy_text,'channel',_channel,'planned_for',_planned_for,'post_url',_post_url,'status',_status));
 end if;
 return v_id;
end $function$
```

### OID 18457 — public.media_save_social_stats
```sql
CREATE OR REPLACE FUNCTION public.media_save_social_stats(_record_id uuid,_reach bigint,_impressions bigint,_likes bigint,_comments bigint,_shares bigint,_saves bigint,_link_clicks bigint,_followers_gained bigint,_posted_at date,_post_url text,_reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.social_posts%rowtype; v_override boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 if least(_reach,_impressions,_likes,_comments,_shares,_saves,_link_clicks,_followers_gained)<0 then raise exception 'Stats cannot be negative'; end if;
 select * into v_old from public.social_posts where id=_record_id for update;
 if not found then raise exception 'Social post not found'; end if;
 v_admin:=public.media_is_current_user_platform_admin(); v_override:=v_admin and v_old.created_by<>auth.uid();
 if v_override and (length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000) then raise exception 'Administrator override reason (3–1000 characters) required'; end if;
 update public.social_posts set reach=_reach,impressions=_impressions,likes=_likes,comments=_comments,shares=_shares,saves=_saves,
  link_clicks=_link_clicks,followers_gained=_followers_gained,
  posted_at=case when status='posted' then coalesce(_posted_at,posted_at) else posted_at end,
  post_url=nullif(btrim(_post_url),''),updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
 values(auth.uid(),_record_id,'social_post','stats_updated',nullif(btrim(_reason),''),v_override,
  jsonb_build_object('reach',v_old.reach,'impressions',v_old.impressions,'likes',v_old.likes,'comments',v_old.comments,'shares',v_old.shares,'saves',v_old.saves,'link_clicks',v_old.link_clicks,'followers_gained',v_old.followers_gained,'posted_at',v_old.posted_at,'post_url',v_old.post_url),
  jsonb_build_object('reach',_reach,'impressions',_impressions,'likes',_likes,'comments',_comments,'shares',_shares,'saves',_saves,'link_clicks',_link_clicks,'followers_gained',_followers_gained,'posted_at',case when v_old.status='posted' then coalesce(_posted_at,v_old.posted_at) else v_old.posted_at end,'post_url',_post_url));
 return true;
end $function$
```

### OID 18459 — public.media_set_fan_photo_status
```sql
CREATE OR REPLACE FUNCTION public.media_set_fan_photo_status(_record_id uuid,_approved boolean,_consent_confirmed boolean,_identifiable_children boolean,_child_consent_confirmed boolean,_reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.fan_gallery%rowtype; v_override boolean; v_children boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 select * into v_old from public.fan_gallery where id=_record_id for update;
 if not found then raise exception 'Fan photo not found'; end if;
 v_admin:=public.media_is_current_user_platform_admin(); v_children:=v_old.identifiable_children or coalesce(_identifiable_children,false);
 if _approved and not coalesce(_consent_confirmed,false) then raise exception 'Confirm that fans are aware or the photo was taken in a public matchday setting'; end if;
 if _approved and v_children and not coalesce(_child_consent_confirmed,false) then raise exception 'Approval blocked: identifiable children require consent confirmation'; end if;
 v_override:=v_admin and v_old.created_by<>auth.uid();
 if v_override and (length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000) then raise exception 'Administrator override reason (3–1000 characters) required'; end if;
 update public.fan_gallery set status=case when _approved then 'approved' else 'draft' end,
  consent_confirmed=coalesce(_consent_confirmed,false),identifiable_children=v_children,
  child_consent_confirmed=case when v_children then coalesce(_child_consent_confirmed,false) else false end,
  approved_by=case when _approved then auth.uid() else null end,approved_at=case when _approved then now() else null end,
  updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
 values(auth.uid(),_record_id,'fan_gallery',case when _approved then 'approved' else 'unapproved' end,nullif(btrim(_reason),''),
  v_override,jsonb_build_object('status',v_old.status,'consent_confirmed',v_old.consent_confirmed,'identifiable_children',v_old.identifiable_children,'child_consent_confirmed',v_old.child_consent_confirmed),
  jsonb_build_object('status',case when _approved then 'approved' else 'draft' end,'consent_confirmed',_consent_confirmed,'identifiable_children',v_children,'child_consent_confirmed',case when v_children then _child_consent_confirmed else false end));
 return true;
end $function$
```

### OID 18456 — public.media_set_social_status
```sql
CREATE OR REPLACE FUNCTION public.media_set_social_status(_record_id uuid,_new_status text,_reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_admin boolean; v_old public.social_posts%rowtype; v_override boolean;
begin
 if auth.uid() is null or not public.media_can_manage() then raise exception 'Media Team access required'; end if;
 if _new_status not in ('approved','drafted','posted') then raise exception 'Invalid social post status'; end if;
 select * into v_old from public.social_posts where id=_record_id for update;
 if not found then raise exception 'Social post not found'; end if;
 v_admin:=public.media_is_current_user_platform_admin();
 if not v_admin and v_old.created_by<>auth.uid() then raise exception 'Media Team members may approve their own social posts'; end if;
 if _new_status='approved' and v_old.status not in ('drafted','approved') then raise exception 'Save the post as drafted before approval'; end if;
 if _new_status='posted' and v_old.status<>'approved' then raise exception 'Approve the post before marking it posted'; end if;
 v_override:=v_admin and v_old.created_by<>auth.uid();
 if v_override and (length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000) then raise exception 'Administrator override reason (3–1000 characters) required'; end if;
 update public.social_posts set status=_new_status,
  approved_by=case when _new_status in ('approved','posted') then coalesce(approved_by,auth.uid()) else null end,
  approved_at=case when _new_status in ('approved','posted') then coalesce(approved_at,now()) else null end,
  posted_at=case when _new_status='posted' then coalesce(posted_at,current_date) else null end,
  updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
 values(auth.uid(),_record_id,'social_post','status_'||_new_status,nullif(btrim(_reason),''),v_override,
  jsonb_build_object('status',v_old.status),jsonb_build_object('status',_new_status,'approved_by',case when _new_status in ('approved','posted') then auth.uid() else null end,'posted_at',case when _new_status='posted' then coalesce(v_old.posted_at,current_date) else null end));
 return true;
end $function$
```

### OID 19550 — public.media_set_sponsor_shares
```sql
CREATE OR REPLACE FUNCTION public.media_set_sponsor_shares(_table text,_record_id uuid,_sponsor_record_ids uuid[],_reason text DEFAULT NULL::text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; admin boolean; v_old jsonb; v_new jsonb; v_ids uuid[]:=coalesce(_sponsor_record_ids,'{}'::uuid[]); v_before uuid[];
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not(admin or 'chairman'=any(r) or 'media_team'=any(r)) then raise exception 'Media Team, Chairman or admin required' using errcode='42501'; end if;
 if admin and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Admin override reason required'; end if;
 if _table='social_posts' then select to_jsonb(p) into v_old from public.social_posts p where p.id=_record_id for update;
 elsif _table='fan_gallery' then select to_jsonb(p) into v_old from public.fan_gallery p where p.id=_record_id for update;
 else raise exception 'Unsupported media record type'; end if;
 if v_old is null then raise exception 'Media record not found'; end if;
 if not admin and not('chairman'=any(r) or 'media_team'=any(r) or (v_old->>'created_by')::uuid=auth.uid()) then raise exception 'Media Team or authorised club lead required' using errcode='42501'; end if;
 if exists(select 1 from unnest(v_ids) x where not exists(select 1 from private.club_records c where c.id=x and c.record_type='sponsor' and c.publication_status='approved')) then raise exception 'Every shared sponsor must be an approved sponsor record'; end if;
 select coalesce(array_agg(sh.sponsor_record_id order by sh.sponsor_record_id),'{}'::uuid[]) into v_before from private.sponsor_media_shares sh where sh.media_table=_table and sh.media_record_id=_record_id;
 v_old:=v_old||jsonb_build_object('share_with_sponsor_ids',v_before);
 delete from private.sponsor_media_shares where media_table=_table and media_record_id=_record_id;
 insert into private.sponsor_media_shares(media_table,media_record_id,sponsor_record_id,shared_by) select _table,_record_id,x,auth.uid() from unnest(v_ids) x;
 v_new:=jsonb_build_object('share_with_sponsor_ids',v_ids);
 insert into private.media_record_audit(actor_user_id,record_id,record_type,action_key,reason,is_admin_override,old_data,new_data)
 values(auth.uid(),_record_id,case when _table='social_posts' then 'social_post' else 'fan_gallery' end,'sponsor_share_changed',nullif(btrim(_reason),''),admin,v_old,v_new);
 return jsonb_build_object('ok',true,'share_with_sponsor_ids',to_jsonb(v_ids));
end $function$
```

### OID 21122 — public.record_event
```sql
CREATE OR REPLACE FUNCTION public.record_event(_event_type text,_visitor_id uuid,_source text DEFAULT 'unknown'::text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_count integer;
begin
 if _event_type not in ('install','install_prompt_shown','install_prompt_accepted','app_open') then raise exception 'Invalid event type' using errcode='22023'; end if;
 if _visitor_id is null then raise exception 'visitor_id required' using errcode='22023'; end if;
 if _source not in ('home','app','unknown') then raise exception 'Invalid source' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(_visitor_id::text,0));
 if _event_type='install' and exists(select 1 from private.analytics_events where visitor_id=_visitor_id and event_type='install') then return true; end if;
 select count(*) into v_count from private.analytics_events where visitor_id=_visitor_id and created_at>now()-interval '1 minute';
 if v_count>=20 then raise exception 'Event rate limit exceeded' using errcode='54000'; end if;
 insert into private.analytics_events(event_type,visitor_id,source) values(_event_type,_visitor_id,_source)
 on conflict(visitor_id) where event_type='install' do nothing;
 return true;
end;
$function$
```

### OID 18323 — public.secretary_find_player_duplicates
```sql
CREATE OR REPLACE FUNCTION public.secretary_find_player_duplicates(_name text,_date_of_birth date DEFAULT NULL::date,_fkf_number text DEFAULT NULL::text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare adm boolean; r text[]; result jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not(adm or 'chairman'=any(r) or 'secretary'=any(r) or 'team_manager'=any(r)) then raise exception 'Player register access required' using errcode='42501'; end if;
 if length(btrim(coalesce(_name,'')))<2 then raise exception 'Player name is required'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.data->>'name','date_of_birth',p.data->>'date_of_birth','fkf_number',p.data->>'fkf_number','status',p.publication_status,'score',
  case when nullif(_fkf_number,'') is not null and p.data->>'fkf_number'=_fkf_number then 1.0
       when _date_of_birth is not null and (p.data->>'date_of_birth')::date=_date_of_birth then 0.95
       else greatest(0.0,1.0-(private.secretary_edit_distance(_name,p.data->>'name')::numeric/greatest(length(_name),length(p.data->>'name'),1))) end)
  order by p.created_at desc),'[]'::jsonb) into result
 from private.club_records p where p.record_type='player'
 and ((nullif(_fkf_number,'') is not null and p.data->>'fkf_number'=_fkf_number)
   or (_date_of_birth is not null and p.data->>'date_of_birth' is not null and (p.data->>'date_of_birth')::date=_date_of_birth)
   or private.secretary_edit_distance(_name,p.data->>'name')<=greatest(1,ceil(length(_name)*0.22)::int));
 return result;
end $function$
```

### OID 18319 — public.secretary_get_workspace
```sql
CREATE OR REPLACE FUNCTION public.secretary_get_workspace()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; secretary boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid()); secretary:=coalesce('secretary'=any(r),false);
 if not(adm or 'chairman'=any(r) or secretary) then raise exception 'Secretary workspace access required' using errcode='42501'; end if;
 return jsonb_build_object('roles',to_jsonb(coalesce(r,array[]::text[])),'is_admin',adm,
  'records',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'section_key',s.section_key,'data',s.data,'publication_status',s.publication_status,
   'created_by',s.created_by,'updated_by',s.updated_by,'approved_by',s.approved_by,'approved_at',s.approved_at,'created_at',s.created_at,'updated_at',s.updated_at)
   order by s.updated_at desc) from private.secretary_records s where (adm or 'chairman'=any(r) or secretary)
   and (s.section_key not in ('registration','membership') or adm or 'chairman'=any(r) or secretary)),'[]'::jsonb),
  'finance_summary',case when adm or 'chairman'=any(r) or secretary then jsonb_build_object(
   'income_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where entry_type='income'),0),
   'expenses_kes',coalesce(-(select sum(amount_kes) from private.club_financial_ledger where entry_type='expense'),0)
    -coalesce((select sum(amount_kes) from private.club_financial_ledger where entry_type='expense_reversal'),0),
   'balance_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger),0),
   'pending_requisitions',coalesce((select count(*) from private.treasurer_records where record_type='requisition' and submitted_by=auth.uid() and status in ('pending','queried')),0)) else null end,
  'own_requisitions',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'title',f.title,'amount_kes',f.amount_kes,'status',f.status,'review_reason',f.review_reason,'created_at',f.created_at)
   order by f.created_at desc) from private.treasurer_records f where f.record_type='requisition' and f.submitted_by=auth.uid()),'[]'::jsonb));
end $function$
```

## Capture limitations
Eight rows were returned for offset 40. This file stores a readable transcription of connector-returned definitions, not a byte-preserving schema export. Exact definitions must be reconciled with the authorized client-side PostgreSQL 17.11 schema-only dump. Continue public offsets 48 onward and verify the total routine count.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
