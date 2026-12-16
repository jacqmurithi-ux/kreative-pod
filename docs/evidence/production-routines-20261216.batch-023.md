# Production routine definitions — batch 023

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: deterministic ordinal page 106–110, ordered by schema, routine name, identity arguments and OID.
- Exactly five rows returned. Full pg_get_functiondef bodies persisted.

## 106. public.secretary_get_workspace()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.secretary_get_workspace()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; secretary boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 secretary:=coalesce('secretary'=any(r),false);
 if not (adm or 'chairman'=any(r) or secretary) then raise exception 'Secretary workspace access required' using errcode='42501'; end if;
 return jsonb_build_object(
  'roles',to_jsonb(coalesce(r,array[]::text[])), 'is_admin',adm,
  'records',coalesce((select jsonb_agg(jsonb_build_object(
    'id',s.id,'section_key',s.section_key,'data',s.data,'publication_status',s.publication_status,
    'created_by',s.created_by,'updated_by',s.updated_by,'approved_by',s.approved_by,
    'approved_at',s.approved_at,'created_at',s.created_at,'updated_at',s.updated_at)
    order by s.updated_at desc)
    from private.secretary_records s
    where (adm or 'chairman'=any(r) or secretary)
      and (s.section_key not in ('registration','membership') or adm or 'chairman'=any(r) or secretary)
  ),'[]'::jsonb),
  'finance_summary',case when adm or 'chairman'=any(r) or secretary then
   jsonb_build_object(
    'income_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where entry_type='income'),0),
    'expenses_kes',coalesce(-(select sum(amount_kes) from private.club_financial_ledger where entry_type='expense'),0)
      -coalesce((select sum(amount_kes) from private.club_financial_ledger where entry_type='expense_reversal'),0),
    'balance_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger),0),
    'pending_requisitions',coalesce((select count(*) from private.treasurer_records where record_type='requisition' and submitted_by=auth.uid() and status in ('pending','queried')),0)
   ) else null end,
  'own_requisitions',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'title',f.title,'amount_kes',f.amount_kes,
     'status',f.status,'review_reason',f.review_reason,'created_at',f.created_at)
     order by f.created_at desc) from private.treasurer_records f
     where f.record_type='requisition' and f.submitted_by=auth.uid()),'[]'::jsonb)
 );
end $function$
```

## 107. public.secretary_log_duplicate_decision(_record_id uuid, _match_id uuid, _resolution text, _reason text)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.secretary_log_duplicate_decision(_record_id uuid, _match_id uuid, _resolution text, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; p private.club_records%rowtype; m private.club_records%rowtype;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not (adm or 'chairman'=any(r) or 'secretary'=any(r) or 'team_manager'=any(r)) then raise exception 'Player register access required'; end if;
 if _resolution not in ('not_duplicate') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Resolution and reason required'; end if;
 select * into p from private.club_records where id=_record_id and record_type='player';
 if not found then raise exception 'Player record not found'; end if;
 if _match_id is not null then
  select * into m from private.club_records where id=_match_id and record_type='player';
  if not found then raise exception 'Matching player record not found'; end if;
 end if;
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(_record_id,'membership',auth.uid(),'player_duplicate_marked_not_duplicate',
  jsonb_build_object('name',p.data->>'name','matched_record_id',_match_id),
  jsonb_build_object('resolution',_resolution,'match_name',m.data->>'name'),p.publication_status,p.publication_status,adm or 'chairman'=any(r),btrim(_reason));
 return true;
end $function$
```

## 108. public.secretary_merge_player_records(_keep_id uuid, _duplicate_id uuid, _reason text)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.secretary_merge_player_records(_keep_id uuid, _duplicate_id uuid, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; keep private.club_records%rowtype; dup private.club_records%rowtype; merged jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid());
 if not (adm or 'chairman'=any(r) or 'secretary'=any(r) or 'team_manager'=any(r)) then raise exception 'Secretary or authorized player-register manager required'; end if;
 if _keep_id=_duplicate_id or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Choose two different records and provide a reason'; end if;
 select * into keep from private.club_records where id=_keep_id and record_type='player' for update;
 select * into dup from private.club_records where id=_duplicate_id and record_type='player' for update;
 if keep.id is null or dup.id is null then raise exception 'Both player records must exist'; end if;
 merged:=dup.data||keep.data;
 update private.club_records set data=merged,publication_status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=keep.id;
 update private.club_records set publication_status='archived',updated_by=auth.uid(),updated_at=now() where id=dup.id;
 insert into private.club_record_audit(actor_user_id,record_id,record_type,action_key,reason)
 values(auth.uid(),keep.id,'player','duplicate_merge_kept',btrim(_reason)),(auth.uid(),dup.id,'player','duplicate_merge_archived_into_'||keep.id::text,btrim(_reason));
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(keep.id,'membership',auth.uid(),'player_duplicate_merge',jsonb_build_object('data',keep.data),jsonb_build_object('data',merged,'duplicate_id',dup.id),keep.publication_status,'draft',adm or 'chairman'=any(r),btrim(_reason));
 return true;
end $function$
```

## 109. public.secretary_save_record(_id uuid, _section_key text, _data jsonb, _reason text)
Owner postgres; PL/pgSQL; returns uuid; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.secretary_save_record(_id uuid, _section_key text, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare adm boolean; sec boolean; old private.secretary_records%rowtype; rid uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 adm:=private.is_active_platform_admin(auth.uid());
 sec:='secretary'=any(private.current_club_roles());
 if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then raise exception 'Secretary or admin required' using errcode='42501'; end if;
 if _section_key not in ('meeting','correspondence','registration','membership','document','notice','election','report') then raise exception 'Unsupported Secretary record type'; end if;
 if jsonb_typeof(coalesce(_data,'{}'::jsonb))<>'object' then raise exception 'Record data must be an object'; end if;
 if length(btrim(coalesce(_data->>'title',_data->>'name',_data->>'subject',''))) < 2 then raise exception 'A title, name or subject is required'; end if;
 if _id is null then
  insert into private.secretary_records(section_key,data,publication_status,created_by,updated_by)
  values(_section_key,_data,'draft',auth.uid(),auth.uid()) returning id into rid;
  insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,new_data,new_status,is_admin_override)
  values(rid,_section_key,auth.uid(),'record_created',_data,'draft',adm or 'chairman'=any(private.current_club_roles()));
 else
  select * into old from private.secretary_records where id=_id for update;
  if not found then raise exception 'Secretary record not found'; end if;
  if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then
   raise exception 'Only the Secretary who created this record or an admin may edit it' using errcode='42501';
  end if;
  if old.publication_status='approved' and not (adm or 'chairman'=any(private.current_club_roles())) then
   raise exception 'Approved records require admin override; create a correction draft instead' using errcode='42501';
  end if;
  if (adm or 'chairman'=any(private.current_club_roles())) and length(btrim(coalesce(_reason,'')))<3 then
   raise exception 'A reason of at least 3 characters is required for admin overrides' using errcode='22023';
  end if;
  update private.secretary_records set section_key=_section_key,data=_data,publication_status='draft',
    approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=_id;
  rid:=_id;
  insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
  values(rid,_section_key,auth.uid(),'record_updated',old.data,_data,old.publication_status,'draft',adm or 'chairman'=any(private.current_club_roles()),
    case when adm or 'chairman'=any(private.current_club_roles()) then btrim(_reason) else null end);
 end if;
 return rid;
end $function$
```

## 110. public.secretary_set_status(_id uuid, _status text, _reason text)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; empty search_path; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.secretary_set_status(_id uuid, _status text, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare adm boolean; sec boolean; old private.secretary_records%rowtype;
begin
 if auth.uid() is null then raise exception 'Sign-in required' using errcode='42501'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); sec:='secretary'=any(private.current_club_roles());
 if not (adm or 'chairman'=any(private.current_club_roles()) or sec) then raise exception 'Secretary or admin required' using errcode='42501'; end if;
 if _status not in ('approved','draft','archived') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Valid status and reason required'; end if;
 select * into old from private.secretary_records where id=_id for update;
 if not found then raise exception 'Secretary record not found'; end if;
 if not (adm or 'chairman'=any(private.current_club_roles()) or (sec and old.created_by=auth.uid())) then raise exception 'Not permitted to review this record' using errcode='42501'; end if;
 if _status='approved' and not (adm or 'chairman'=any(private.current_club_roles())) then
  raise exception 'Secretary records must be approved by Chairman or admin' using errcode='42501';
 end if;
 update private.secretary_records set publication_status=_status,
  approved_by=case when _status='approved' then auth.uid() else null end,
  approved_at=case when _status='approved' then now() else null end,
  updated_by=auth.uid(),updated_at=now() where id=_id;
 insert into private.tm_record_audit(record_id,section_key,actor_user_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(old.id,old.section_key,auth.uid(),'publication_'||_status,old.data,old.data,old.publication_status,_status,adm or 'chairman'=any(private.current_club_roles()),btrim(_reason));
 return true;
end $function$
```

## Notes
Function bodies reference private.secretary_records, private.club_records, private.club_financial_ledger, private.treasurer_records, private.tm_record_audit and helper functions. Treat body references as source-level dependency evidence, not a complete pg_depend manifest.
