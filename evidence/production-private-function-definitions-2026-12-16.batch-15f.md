# Production private function source — batch 15F (offset 48)

PostgreSQL 17.11 catalogue query, 2026-12-16. Exactly eight rows returned. Read-only.
All owners postgres, non-leakproof, non-strict, parallel unsafe, search_path empty.

## Exact definitions

**OID 18851 — private.sponsor_workspace_guard()**; SECURITY DEFINER, VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sponsor_workspace_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare admin boolean; r text[]; before_j jsonb; after_j jsonb; record_key uuid; table_key text; sponsor_request_allowed boolean:=false;
begin
 admin:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if tg_table_name='sponsor_contributions' then
   if tg_op='UPDATE' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r) or 'treasurer'=any(r)) then raise exception 'Not authorized to update sponsor contribution'; end if;
   if tg_op='INSERT' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) then raise exception 'Sponsor Lead or admin required'; end if;
   if tg_op='UPDATE' and (new.receipt_status is distinct from old.receipt_status or new.received_amount_kes is distinct from old.received_amount_kes or new.treasurer_confirmed_by is distinct from old.treasurer_confirmed_by or new.treasurer_confirmed_at is distinct from old.treasurer_confirmed_at) and not (admin or 'treasurer'=any(r)) then raise exception 'Only Treasurer or admin can confirm received money'; end if;
 end if;
 if tg_table_name='sponsor_role_requests' and tg_op='INSERT' and 'sponsor'=any(r) then
   sponsor_request_allowed:=new.requested_by=auth.uid() and new.sponsor_record_id=private.current_sponsor_record_id() and new.target_role='sponsor_lead' and new.status='submitted';
 end if;
 if tg_table_name<>'sponsor_contributions' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) and not sponsor_request_allowed then
   if tg_table_name='sponsor_role_requests' and tg_op='UPDATE' and ((new.status is distinct from old.status) and (('media_team'=any(r) and old.target_role='media_team') or ('secretary'=any(r) and old.target_role='secretary'))) then null;
   else raise exception 'Sponsor Lead or Platform Admin required'; end if;
 end if;
 if tg_op='INSERT' then before_j:=null; after_j:=to_jsonb(new); record_key:=new.id;
 elsif tg_op='UPDATE' then before_j:=to_jsonb(old); after_j:=to_jsonb(new); record_key:=new.id;
 else before_j:=to_jsonb(old); after_j:=null; record_key:=old.id; end if;
 table_key:=tg_table_name;
 if admin and tg_op='UPDATE' and before_j is distinct from after_j then
  insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
  values(auth.uid(),table_key,record_key,'admin_override',before_j,after_j,'Administrative override');
 end if;
 if tg_op='DELETE' then return old; end if;
 new.updated_by:=auth.uid(); new.updated_at:=now(); return new;
end $function$
```

**OID 21202 — private.sync_public_sponsor(_record_id uuid)**; DEFINER, VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor(_record_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 delete from public.public_partners where id=_record_id;
 insert into public.public_partners(id,name,support_type,public_description,website,fan_offer_text,updated_at)
 select c.id,nullif(btrim(c.data->>'name'),''),nullif(btrim(c.data->>'support_type'),''),
 nullif(btrim(s.public_description),''),
 case when coalesce(c.data->>'website','') ~* '^https?://' then c.data->>'website' else null end,
 case when s.fan_offer_enabled then nullif(btrim(s.fan_offer_text),'') else null end,now()
 from private.club_records c join public.sponsor_public_settings s on s.sponsor_record_id=c.id
 where c.id=_record_id and c.record_type='sponsor' and c.publication_status='approved' and s.show_on_public_wall;
end
$function$
```

**OID 21203 — private.sync_public_sponsor_from_record()**; DEFINER, VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor_from_record()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if tg_op='DELETE' then perform private.sync_public_sponsor(old.id); return old; end if;
 perform private.sync_public_sponsor(new.id); return new;
end
$function$
```

**OID 21204 — private.sync_public_sponsor_from_settings()**; DEFINER, VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor_from_settings()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if tg_op='DELETE' then perform private.sync_public_sponsor(old.sponsor_record_id); return old; end if;
 perform private.sync_public_sponsor(new.sponsor_record_id); return new;
end
$function$
```

**OID 17758 — private.touch_updated_at()**; INVOKER, VOLATILE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.touch_updated_at()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin new.updated_at := pg_catalog.now(); return new; end;
$function$
```

**OID 17940 — private.user_has_active_club_role(_user_id uuid,_role text)**; DEFINER, STABLE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.user_has_active_club_role(_user_id uuid, _role text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
 select exists(select 1 from private.role_assignments ra
 join private.account_access aa on aa.user_id=ra.user_id
 join auth.users u on u.id=ra.user_id
 where ra.user_id=_user_id and ra.role_key=_role and ra.active
 and aa.status='approved' and u.email_confirmed_at is not null)
$function$
```

**OID 17933 — private.valid_club_record_data(_type text,_data jsonb)**; INVOKER, IMMUTABLE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.valid_club_record_data(_type text, _data jsonb)
 RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO ''
AS $function$
declare v_allowed text[]; v_required text; v_key text; v_value text;
begin
 if _data is null or jsonb_typeof(_data)<>'object' then return false; end if;
 case _type
  when 'player' then v_allowed:=array['name','position','bio','squad_number','date_of_birth','fkf_number']; v_required:='name';
  when 'fixture' then v_allowed:=array['opponent','match_date','venue','result']; v_required:='opponent';
  when 'news' then v_allowed:=array['title','summary','body','category']; v_required:='title';
  when 'sponsor' then v_allowed:=array['name','support_type','details','website']; v_required:='name';
  when 'activity' then v_allowed:=array['title','date','location','details']; v_required:='title';
  else return false;
 end case;
 if not (_data ? v_required) or jsonb_typeof(_data->v_required)<>'string' or length(btrim(_data->>v_required))=0 then return false; end if;
 for v_key in select jsonb_object_keys(_data) loop
  if not (v_key=any(v_allowed)) or jsonb_typeof(_data->v_key)<>'string' then return false; end if;
  v_value:=_data->>v_key;
  if length(v_value)>3000 then return false; end if;
  if v_key='date_of_birth' and v_value<>'' and (length(v_value)<>10 or substring(v_value,5,1)<>'-' or substring(v_value,8,1)<>'-') then return false; end if;
 end loop;
 return true;
end $function$
```

**OID 18150 — private.valid_coach_record_data(_section text,_data jsonb)**; INVOKER, IMMUTABLE; ACL postgres only.
```sql
CREATE OR REPLACE FUNCTION private.valid_coach_record_data(_section text, _data jsonb)
 RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO ''
AS $function$
declare allowed text[]; required_key text; k text;
begin
 if _data is null or jsonb_typeof(_data)<>'object' then return false; end if;
 case _section
  when 'training_plans' then allowed:=array['week_start','session_date','objectives','drills','duration_minutes','notes']; required_key:='session_date';
  when 'training_attendance' then allowed:=array['session_date','player_name','attendance_status','coach_notes']; required_key:='player_name';
  when 'match_selection' then allowed:=array['fixture','match_date','formation','starting_xi','substitutes','player_roles','coach_notes']; required_key:='fixture';
  when 'tactics_match_prep' then allowed:=array['fixture','opponent_notes','game_plan','set_pieces','notes']; required_key:='fixture';
  when 'player_performance' then allowed:=array['fixture','player_name','rating','goals','assists','minutes_played','strengths','development_areas']; required_key:='player_name';
  when 'match_analysis' then allowed:=array['fixture','match_date','review','worked_well','to_fix','notes']; required_key:='fixture';
  when 'player_development' then allowed:=array['player_name','age_group','targets','progress','next_review_date','notes']; required_key:='player_name';
  else return false;
 end case;
 if not (_data ? required_key) or jsonb_typeof(_data->required_key)<>'string' or length(btrim(_data->>required_key))=0 then return false; end if;
 for k in select jsonb_object_keys(_data) loop
  if not (k=any(allowed)) or jsonb_typeof(_data->k)<>'string' or length(_data->>k)>5000 then return false; end if;
 end loop;
 return true;
end $function$
```

Eight rows returned at offset 48. Final private offset 56 remains to capture. Definitions are copied from live query output; compare against eventual pg_dump for byte-level fidelity.
No writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
