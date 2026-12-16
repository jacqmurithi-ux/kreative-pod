# Production private function source — batch 15G (offset 56)

PostgreSQL 17.11 catalogue query, 2026-12-16. Two rows returned; catalogue count is 58 private functions, so this is the final page. Read-only.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 56;
```

## Exact returned definitions

**OID 17995 — private.valid_tm_record_data(_s text,_d jsonb)**; owner postgres; SECURITY INVOKER; IMMUTABLE; ACL `{postgres=X/postgres}`; search_path empty.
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

**OID 19664 — private.validate_home_attendance_fixture()**; owner postgres; SECURITY DEFINER; VOLATILE; ACL `{postgres=X/postgres}`; search_path empty.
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
    new.id := old.id; new.fixture_id := old.fixture_id; new.recorded_by := old.recorded_by; new.recorded_at := old.recorded_at;
  end if;
  return new;
end;
$function$
```

## Pagination verification
Independent count: 58 private functions. Offset 56 returned exactly 2. Batches at offsets 0, 8, 16, 24, 32, 40, 48, and 56 cover 58 records by page boundaries. This confirms catalogue pagination coverage, not yet byte-for-byte source reconciliation with a canonical schema-only dump. Earlier batch files 15A–15F and this final batch have been separately persisted; some batch files are curated textual representations and should be reconciled against pg_dump.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
