# Production routine definitions — batch 015

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 70.
- Page size 5; catalog inventory previously counted 166.

## 1. public.club_news_save(_id uuid, _title text, _body text, _publish boolean, _poster_path text, _remove_poster boolean)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_news_save(_id uuid, _title text, _body text, _publish boolean, _poster_path text DEFAULT NULL::text, _remove_poster boolean DEFAULT false)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_id uuid; v_status text;
begin
 if not public.club_news_can_manage() then raise exception 'Media Team access required' using errcode='42501'; end if;
 if length(btrim(coalesce(_title,''))) not between 3 and 180 or length(btrim(coalesce(_body,''))) not between 3 and 5000 then raise exception 'Title must be 3–180 characters and news body 3–5000 characters'; end if;
 if _poster_path is not null and (length(_poster_path)>500 or split_part(_poster_path,'/',1)<>auth.uid()::text or _poster_path !~* '[.](jpg|jpeg|png|webp)$') then raise exception 'Poster path is invalid'; end if;
 perform pg_advisory_xact_lock(hashtext('club_news_published_limit'));
 if _publish and (select count(*) from public.club_news where status='published' and id is distinct from _id)>=3 then raise exception 'Three news items are already published. Delete or unpublish an older item first.'; end if;
 v_status:=case when _publish then 'published' else 'draft' end;
 if _id is null then
  insert into public.club_news(title,body,status,published_at,poster_path,created_by,updated_by) values(btrim(_title),btrim(_body),v_status,case when _publish then now() end,_poster_path,auth.uid(),auth.uid()) returning id into v_id;
 else
  update public.club_news set title=btrim(_title),body=btrim(_body),status=v_status,published_at=case when _publish then coalesce(published_at,now()) end,poster_path=case when _remove_poster then null when _poster_path is not null then _poster_path else poster_path end,updated_by=auth.uid(),updated_at=now() where id=_id returning id into v_id;
  if v_id is null then raise exception 'News item not found'; end if;
 end if;
 return v_id;
end $function$
```

## 2. public.club_save_record(_record_id uuid, _record_type text, _data jsonb)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_save_record(_record_id uuid, _record_type text, _data jsonb)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; id2 uuid; typ text; creator uuid; oldj jsonb; oldst text; override boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 if not private.valid_club_record_data(_record_type,_data) then raise exception 'Invalid record type or field values'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if not adm and coalesce(array_length(r,1),0)=0 then raise exception 'Approved active club role required'; end if;
 if not adm and not private.role_can_manage_record(r,_record_type) then raise exception 'Your role cannot edit this record type'; end if;
 if not adm and _record_type='player' and 'coach'=any(r) and not ('team_manager'=any(r) or 'chairman'=any(r)) then raise exception 'Coach role is read-only for player records'; end if;
 if _record_id is not null then
  select record_type,created_by,data,publication_status into typ,creator,oldj,oldst from private.club_records where id=_record_id for update;
  if not found then raise exception 'Record not found'; end if;
  if not adm and (not private.role_can_manage_record(r,typ) or not private.can_manage_club_record(r,false,creator)) then raise exception 'Your role cannot edit this record'; end if;
  if not adm and typ='player' and 'coach'=any(r) and not ('team_manager'=any(r) or 'chairman'=any(r)) then raise exception 'Coach role is read-only for player records'; end if;
  override:=adm or 'chairman'=any(r);
  update private.club_records set record_type=_record_type,data=_data,publication_status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=_record_id returning id into id2;
  insert into private.club_record_audit(actor_user_id,record_id,record_type,action_key,reason,old_data,new_data,is_admin_override,old_status,new_status)
  values(auth.uid(),id2,_record_type,case when override then 'admin_override_updated' else 'record_updated' end,case when override then 'Administrator override; saved as draft' else 'Saved as draft; approval reset' end,oldj,_data,override,oldst,'draft');
 else
  insert into private.club_records(record_type,data,created_by,updated_by) values(_record_type,_data,auth.uid(),auth.uid()) returning id into id2;
  insert into private.club_record_audit(actor_user_id,record_id,record_type,action_key,new_data) values(auth.uid(),id2,_record_type,'record_created',_data);
 end if;
 return id2;
end
$function$
```

## 3. public.club_set_publication_status(_record_id uuid, _new_status text, _reason text)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_set_publication_status(_record_id uuid, _new_status text, _reason text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_is_admin boolean; v_roles text[]; v_type text; v_data jsonb; v_updated timestamptz; match_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 v_is_admin:=private.is_active_platform_admin(auth.uid()); v_roles:=private.current_club_roles();
 if _new_status not in('approved','archived','draft') then raise exception 'Invalid publication status'; end if;
 if _reason is null or length(btrim(_reason))<3 or length(_reason)>1000 then raise exception 'Reason of 3 to 1000 characters required'; end if;
 select record_type,data,updated_at into v_type,v_data,v_updated from private.club_records where id=_record_id for update;
 if not found then raise exception 'Record not found'; end if;
 if not v_is_admin and not private.role_can_approve_record(v_roles,v_type) then raise exception 'Your role cannot approve or change publication status for this record type'; end if;
 if _new_status='approved' and v_type='player' then
  select p.id into match_id from private.club_records p
  where p.record_type='player' and p.id<>_record_id and p.publication_status<>'archived'
  and private.secretary_edit_distance(coalesce(v_data->>'name',''),coalesce(p.data->>'name','')) <= greatest(1,ceil(length(coalesce(v_data->>'name',''))*0.22)::int)
  and length(coalesce(p.data->>'name',''))>1
  and not exists(select 1 from private.tm_record_audit a where a.record_id=_record_id and a.action_key='player_duplicate_marked_not_duplicate' and a.old_data->>'matched_record_id'=p.id::text and a.created_at>=v_updated)
  order by p.created_at desc limit 1;
  if match_id is not null then raise exception 'Likely duplicate player detected (record %). Review matching records and merge, mark not duplicate with a reason, or cancel before approval.',match_id using errcode='23514'; end if;
 end if;
 update private.club_records set publication_status=_new_status,approved_by=case when _new_status='approved' then auth.uid() else null end,approved_at=case when _new_status='approved' then now() else null end,updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.club_record_audit(actor_user_id,record_id,record_type,action_key,reason) values(auth.uid(),_record_id,v_type,'publication_'||_new_status,btrim(_reason));
 return true;
end
$function$
```

## 4. public.coach_get_dashboard()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.coach_get_dashboard()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; rows jsonb; squad jsonb; fitness jsonb; discipline jsonb; fixtures jsonb; activities jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if not (adm or 'chairman'=any(r) or 'coach'=any(r)) then raise exception 'Coach or administrator access required'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'section_key',c.section_key,'data',c.data,'publication_status',c.publication_status,'created_by',c.created_by,'updated_by',c.updated_by,'created_at',c.created_at,'updated_at',c.updated_at,'approved_at',c.approved_at,'is_admin_override',(c.created_by<>c.updated_by and (adm or 'chairman'=any(r))) order by c.updated_at desc),'[]'::jsonb) into rows
 from private.coach_records c where adm or 'chairman'=any(r) or c.created_by=auth.uid();
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'data',jsonb_strip_nulls(jsonb_build_object('name',t.data->'player_name','position',t.data->'position','age_group',t.data->'age_group','availability_status',t.data->'availability_status','fitness_status',t.data->'fitness_status'))) order by coalesce(t.data->>'player_name','')),'[]'::jsonb) into squad from private.tm_records t where t.section_key='squad_admin' and t.publication_status<>'archived';
 select coalesce(jsonb_agg(jsonb_build_object('player_name',t.data->'player_name','availability_status',t.data->'availability_status','fitness_status',t.data->'fitness_status','return_status',t.data->'return_status')),'[]'::jsonb) into fitness from private.tm_records t where t.section_key='discipline_welfare' and (t.data ? 'availability_status' or t.data ? 'fitness_status' or t.data ? 'return_status');
 select coalesce(jsonb_agg(jsonb_build_object('player_name',t.data->'player_name','cards',t.data->'cards','suspension_status',t.data->'suspension_status')),'[]'::jsonb) into discipline from private.tm_records t where t.section_key='discipline_welfare' and (t.data ? 'cards' or t.data ? 'suspension_status');
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'data',c.data,'publication_status',c.publication_status)),'[]'::jsonb) into fixtures from private.club_records c where c.record_type='fixture' and c.publication_status<>'archived';
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'data',c.data,'publication_status',c.publication_status)),'[]'::jsonb) into activities from private.club_records c where c.record_type='activity' and c.publication_status<>'archived';
 return jsonb_build_object('is_admin',adm or 'chairman'=any(r),'roles',to_jsonb(r),'records',rows,'squad',squad,'fitness',fitness,'discipline',discipline,'fixtures',fixtures,'activities',activities);
end $function$
```

## 5. public.coach_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.coach_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; oldrow private.coach_records%rowtype; new_id uuid; over boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles(); over:=adm or 'chairman'=any(r);
 if not (over or 'coach'=any(r)) then raise exception 'Only Coach or administrator can manage Coach records'; end if;
 if not private.valid_coach_record_data(_section_key,_data) then raise exception 'Invalid Coach record fields'; end if;
 if _record_id is not null then
  select * into oldrow from private.coach_records where id=_record_id for update;
  if not found then raise exception 'Coach record not found'; end if;
  if not over and oldrow.created_by<>auth.uid() then raise exception 'Coach can only edit own records'; end if;
  if over and not ('coach'=any(r)) and (_reason is null or length(btrim(_reason))<3 or length(_reason)>1000) then raise exception 'Administrator override reason of 3 to 1000 characters required'; end if;
  update private.coach_records set section_key=_section_key,data=_data,publication_status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=_record_id returning id into new_id;
  insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
  values(auth.uid(),new_id,'coach_'||_section_key,case when over and not ('coach'=any(r)) then 'admin_override_updated' else 'record_updated' end,oldrow.data,_data,oldrow.publication_status,'draft',over,case when over and not ('coach'=any(r)) then btrim(_reason) else 'Saved as draft; approval reset' end);
 else
  insert into private.coach_records(section_key,data,created_by,updated_by) values(_section_key,_data,auth.uid(),auth.uid()) returning id into new_id;
  insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,new_data,new_status,is_admin_override,reason) values(auth.uid(),new_id,'coach_'||_section_key,'record_created',_data,'draft',false,'Coach draft created');
 end if;
 return new_id;
end $function$
```

## Notes
Raw ACLs are not effective privilege results. Function-body dependencies require source review beyond pg_depend. No production writes, grants, revokes or candidate migrations were executed.
