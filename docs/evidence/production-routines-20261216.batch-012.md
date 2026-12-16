# Production routine definitions — batch 012

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 55.
- Page size 5; previously counted total 166.

## 1. private.valid_coach_record_data(_section text, _data jsonb)

- Owner postgres; PL/pgSQL; returns boolean; IMMUTABLE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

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

## 2. private.valid_tm_record_data(_s text, _d jsonb)

- Owner postgres; PL/pgSQL; returns boolean; IMMUTABLE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.valid_tm_record_data(_s text, _d jsonb)
 RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO ''
AS $function$
declare a text[]; req text; k text;
begin
 if _d is null or jsonb_typeof(_d)<>'object' then return false; end if;
 case _s
 when 'squad_admin' then a:=array['player_name','registration_licensing','position','age_group','availability_status','fitness_status','contact_availability','notes'];req:='player_name';
 when 'match_day' then a:=array['fixture','checklist','venue_kickoff','notes'];req:='fixture';
 when 'transport_logistics' then a:=array['fixture','trip_plan','fares_per_player','treasurer_submission'];req:='fixture';
 when 'team_sheet_report' then a:=array['fixture','team_list_submission','post_match_report','notes'];req:='fixture';
 when 'discipline_welfare' then a:=array['player_name','case_type_follow_up','availability_status','fitness_status','return_status','cards','suspension_status','restricted_notes','next_action'];req:='player_name';
 when 'communication' then a:=array['audience','notice','sent_at_channel','change_log'];req:='notice';
 when 'training_coordination' then a:=array['session_date','pitch_booking','attendance','notes'];req:='session_date';
 when 'reporting' then a:=array['period','squad_status','results_needs','management_summary'];req:='period';
 else return false; end case;
 if not(_d?req) or jsonb_typeof(_d->req)<>'string' or length(btrim(_d->>req))=0 then return false; end if;
 for k in select jsonb_object_keys(_d) loop
  if not(k=any(a)) or jsonb_typeof(_d->k)<>'string' or length(_d->>k)>5000 then return false; end if;
 end loop;
 return true;
end $function$
```

## 3. private.validate_home_attendance_fixture()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.validate_home_attendance_fixture()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare fixture_data jsonb;
begin
  select c.data into fixture_data from private.club_records c
  where c.id = new.fixture_id and c.record_type = 'fixture';
  if fixture_data is null then raise exception 'Attendance must link to an existing fixture record'; end if;
  if lower(coalesce(fixture_data->>'match_type','')) not in ('home','home match')
     and lower(coalesce(fixture_data->>'is_home','false')) not in ('true','1','yes') then
    raise exception 'Attendance can only be recorded for home fixtures';
  end if;
  if lower(coalesce(fixture_data->>'match_status', fixture_data->>'status','')) <> 'completed' then
    raise exception 'Attendance can only be recorded for completed home fixtures';
  end if;
  new.updated_at := now();
  if tg_op = 'INSERT' then new.recorded_at := now();
  else
    new.id := old.id; new.fixture_id := old.fixture_id;
    new.recorded_by := old.recorded_by; new.recorded_at := old.recorded_at;
  end if;
  return new;
end;
$function$
```

## 4. public.admin_assign_club_role(_target_user_id uuid, _new_role text, _reason text)

- Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}

```sql
CREATE OR REPLACE FUNCTION public.admin_assign_club_role(_target_user_id uuid, _new_role text, _reason text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_actor uuid := auth.uid(); v_status text; v_verified boolean; v_old_roles jsonb;
begin
  if v_actor is null or not private.is_active_platform_admin(v_actor) then raise exception 'Active Platform Admin required' using errcode = '42501'; end if;
  if _target_user_id is null or _target_user_id = v_actor then raise exception 'Invalid target account' using errcode = '22023'; end if;
  if _new_role not in ('chairman', 'vice_chairman', 'secretary', 'team_manager','treasurer', 'coach', 'sponsor_lead', 'sponsor', 'media_team') then raise exception 'Unsupported club role' using errcode = '22023'; end if;
  if _reason is null or length(pg_catalog.btrim(_reason)) < 3 or length(_reason) > 1000 then raise exception 'A reason of 3 to 1000 characters is required' using errcode = '22023'; end if;
  select aa.status, u.email_confirmed_at is not null into v_status, v_verified
  from private.account_access aa join auth.users u on u.id = aa.user_id
  where aa.user_id = _target_user_id for update of aa;
  if not found then raise exception 'Access request not found' using errcode = 'P0002'; end if;
  if v_status <> 'approved' or not coalesce(v_verified, false) then raise exception 'Target must be email-verified and approved first' using errcode = '22023'; end if;
  select coalesce(pg_catalog.jsonb_agg(role_key order by role_key), '[]'::jsonb) into v_old_roles
  from private.role_assignments where user_id = _target_user_id and active;
  update private.role_assignments set active = false, revoked_at = pg_catalog.now(), revoked_by = v_actor
  where user_id = _target_user_id and active;
  insert into private.role_assignments(user_id, role_key, assigned_by, reason) values (_target_user_id, _new_role, v_actor, _reason);
  insert into private.audit_events(actor_user_id, target_user_id, action_key, old_value, new_value, reason)
  values (v_actor, _target_user_id, 'club_role_changed',pg_catalog.jsonb_build_object('roles', v_old_roles),pg_catalog.jsonb_build_object('role', _new_role), _reason);
  return pg_catalog.jsonb_build_object('ok', true, 'old_roles', v_old_roles, 'new_role', _new_role);
end;
$function$
```

## 5. public.admin_get_audit_events(_limit integer)

- Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}

```sql
CREATE OR REPLACE FUNCTION public.admin_get_audit_events(_limit integer DEFAULT 100)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_actor uuid := auth.uid(); v_result jsonb;
begin
  if v_actor is null or not private.is_active_platform_admin(v_actor) then raise exception 'Active Platform Admin required' using errcode = '42501'; end if;
  if _limit is null or _limit < 1 or _limit > 500 then raise exception 'Limit must be between 1 and 500' using errcode = '22023'; end if;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', e.id,'actor_user_id', e.actor_user_id,'actor_email', actor.email,
    'target_user_id', e.target_user_id,'target_email', target.email,'action', e.action_key,
    'old_value', e.old_value,'new_value', e.new_value,'reason', e.reason,'timestamp', e.created_at
  ) order by e.created_at desc), '[]'::jsonb) into v_result
  from (select * from private.audit_events order by created_at desc limit _limit) e
  left join auth.users actor on actor.id = e.actor_user_id
  left join auth.users target on target.id = e.target_user_id;
  return v_result;
end;
$function$
```

## Notes

- Batch crosses existing club validation and administrative functions. It is included because the bounded inventory scope is the full public/private routine set.
- Raw ACLs preserved. Effective grants and default ACLs remain a separate reconciliation task.
- No production writes, grants, revokes or candidate migrations were executed.
