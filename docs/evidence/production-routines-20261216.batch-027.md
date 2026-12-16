# Production routine evidence — batch 027

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL baseline: 17.11
- Extraction: read-only catalog query
- Ordinals: 126–130 of 166
- Ordering: schema, routine name, identity arguments, OID
- Captured: full `pg_get_functiondef`, owner, language, routine kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Query filter: schemas `public` and `private`.
- No production writes, grants, revokes, or migrations executed.

## 126 — public.sponsor_eval_save(_prospect_id uuid, _scores jsonb, _risks jsonb, _decision text, _reason text, _chairman_approval boolean)

- Result: `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_eval_save(_prospect_id uuid, _scores jsonb, _risks jsonb, _decision text, _reason text, _chairman_approval boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; chairman boolean; w jsonb; score numeric:=0; total_weight numeric:=0; k text; v numeric; band text; risk boolean; rid uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid()); chairman:=admin or 'chairman'=any(r);
 if not private.sponsor_eval_can_manage() then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if _decision not in ('pursue','hold','decline') then raise exception 'Invalid decision'; end if;
 if not exists(select 1 from private.sponsor_prospects p where p.id=_prospect_id) then raise exception 'Prospect not found'; end if;
 select weights into w from private.sponsor_evaluation_settings where id=true;
 if jsonb_typeof(_scores)<>'object' then raise exception 'Scores object required'; end if;
 foreach k in array array['club_fit','financial_capacity','local_relevance','giving_history','decision_access','estimated_value','closing_likelihood'] loop
  if not (_scores ? k) or (_scores->>k) !~ '^[1-5]$' then raise exception 'Each score must be 1-5'; end if;
  v:=(_scores->>k)::numeric; score:=score+v*(w->>k)::numeric; total_weight:=total_weight+(w->>k)::numeric;
 end loop;
 if total_weight<=0 then raise exception 'Weights must sum to a positive value'; end if;
 score:=round((score/(5*total_weight))*100,2);
 band:=case when score>=75 then 'strong' when score>=50 then 'medium' else 'weak' end;
 risk:=coalesce((_risks->>'reputation_risk')::boolean,false) or coalesce((_risks->>'sponsor_conflict')::boolean,false) or coalesce((_risks->>'restricted_category')::boolean,false) or coalesce((_risks->>'youth_risk')::boolean,false);
 if exists(select 1 from private.sponsor_prospects p cross join private.sponsor_evaluation_settings s where p.id=_prospect_id and s.id=true and lower(p.sponsor_category)=any(select lower(x) from unnest(s.restricted_categories) x)) then risk:=true; end if;

 insert into private.sponsor_prospect_evaluations(prospect_id,scores,weights,weighted_score,rating_band,reputation_risk,reputation_notes,sponsor_conflict,conflict_notes,restricted_category,restricted_notes,youth_risk,youth_notes,decision,requested_decision,approval_requested,decision_reason,chairman_approved_by,chairman_approved_at,evaluated_by)
 values(_prospect_id,_scores,w,score,band,coalesce((_risks->>'reputation_risk')::boolean,false),coalesce(_risks->>'reputation_notes',''),coalesce((_risks->>'sponsor_conflict')::boolean,false),coalesce(_risks->>'conflict_notes',''),coalesce((_risks->>'restricted_category')::boolean,false) or exists(select 1 from private.sponsor_prospects p cross join private.sponsor_evaluation_settings s where p.id=_prospect_id and s.id=true and lower(p.sponsor_category)=any(select lower(x) from unnest(s.restricted_categories) x)),case when exists(select 1 from private.sponsor_prospects p cross join private.sponsor_evaluation_settings s where p.id=_prospect_id and s.id=true and lower(p.sponsor_category)=any(select lower(x) from unnest(s.restricted_categories) x)) then concat_ws(' ',nullif(_risks->>'restricted_notes',''),'Automatically matched Chairman restricted-category settings.') else coalesce(_risks->>'restricted_notes','') end,coalesce((_risks->>'youth_risk')::boolean,false),coalesce(_risks->>'youth_notes',''),case when _decision='pursue' and risk and not chairman then 'hold' else _decision end,case when _decision='pursue' and risk and not chairman then _decision end,(_decision='pursue' and risk and not chairman),case when _decision='pursue' and risk and not chairman then 'pursuit requested; Chairman approval required. '||coalesce(_reason,'') else coalesce(_reason,'') end,case when _decision='pursue' and risk and chairman then auth.uid() end,case when _decision='pursue' and risk and chairman then now() end,auth.uid()) returning id into rid;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data,reason) values(auth.uid(),'sponsor_prospect_evaluations',rid,'evaluation_created',jsonb_build_object('prospect_id',_prospect_id,'scores',_scores,'weights',w,'weighted_score',score,'rating_band',band,'risks',_risks,'decision',_decision),_reason);
 return rid;
end $function$
```

## 127 — public.sponsor_eval_save_settings(_weights jsonb, _restricted_categories text[])

- Result: `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_eval_save_settings(_weights jsonb, _restricted_categories text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; total numeric; old_j jsonb; new_j jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not (admin or 'chairman'=any(r)) then raise exception 'Chairman or admin required'; end if;
 select to_jsonb(s) into old_j from private.sponsor_evaluation_settings s where id=true for update;
 if jsonb_typeof(_weights)<>'object' or jsonb_object_length(_weights)<>7 or not (_weights ?& array['club_fit','financial_capacity','local_relevance','giving_history','decision_access','estimated_value','closing_likelihood']) then raise exception 'Exactly all seven weight keys are required'; end if;
 if exists(select 1 from jsonb_each_text(_weights) x where x.key not in ('club_fit','financial_capacity','local_relevance','giving_history','decision_access','estimated_value','closing_likelihood') or x.value !~ '^[0-9]+([.][0-9]+)?$' or x.value::numeric<0 or x.value::numeric>100) then raise exception 'Weights must be numbers from 0 to 100'; end if;
 total:=coalesce((select sum(value::numeric) from jsonb_each_text(_weights)),0);
 if abs(total-100)>0.01 then raise exception 'Weights must total 100 percent'; end if;
 insert into private.sponsor_evaluation_settings(id,weights,restricted_categories,updated_by,updated_at) values(true,_weights,coalesce(_restricted_categories,'{}'),auth.uid(),now())
 on conflict(id) do update set weights=excluded.weights,restricted_categories=excluded.restricted_categories,updated_by=excluded.updated_by,updated_at=now();
 select to_jsonb(s) into new_j from private.sponsor_evaluation_settings s where id=true;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_evaluation_settings',null,case when admin then 'admin_override' else 'evaluation_settings_updated' end,old_j,new_j,'Chairman/admin changed scoring weights or restricted categories');
end $function$
```

## 128 — public.sponsor_home_attendance_summary()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `s`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_home_attendance_summary()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sponsor_id uuid;
begin
  if auth.uid() is null then raise exception 'Sign-in required'; end if;
  if not ('sponsor'=any(private.current_club_roles())) then
    raise exception 'Sponsor account required' using errcode='42501';
  end if;
  sponsor_id := private.current_sponsor_record_id();
  if sponsor_id is null then raise exception 'Approved sponsor link required' using errcode='42501'; end if;
  return jsonb_build_object(
    'month_average', (
      select round(avg(a.attendance_count)::numeric,1)
      from public.match_attendance a
      join private.club_records c on c.id=a.fixture_id
      where c.record_type='fixture'
        and (lower(coalesce(c.data->>'match_type','')) in ('home','home match')
          or lower(coalesce(c.data->>'is_home','false')) in ('true','1','yes'))
        and lower(coalesce(c.data->>'match_status',c.data->>'status',''))='completed'
        and date_trunc('month', nullif(c.data->>'match_date','')::date)=date_trunc('month', current_date)
    ),
    'season_average', (
      select round(avg(a.attendance_count)::numeric,1)
      from public.match_attendance a
      join private.club_records c on c.id=a.fixture_id
      where c.record_type='fixture'
        and (lower(coalesce(c.data->>'match_type','')) in ('home','home match')
          or lower(coalesce(c.data->>'is_home','false')) in ('true','1','yes'))
        and lower(coalesce(c.data->>'match_status',c.data->>'status',''))='completed'
        and date_part('year', nullif(c.data->>'match_date','')::date)=date_part('year', current_date)
    ),
    'last_five', coalesce((
      select jsonb_agg(jsonb_build_object(
        'match_date',c.data->>'match_date',
        'opponent',c.data->>'opponent',
        'competition',c.data->>'competition',
        'attendance_count',a.attendance_count
      ) order by nullif(c.data->>'match_date','')::date desc)
      from (
        select c.id,c.data from private.club_records c
        where c.record_type='fixture'
          and (lower(coalesce(c.data->>'match_type','')) in ('home','home match')
            or lower(coalesce(c.data->>'is_home','false')) in ('true','1','yes'))
          and lower(coalesce(c.data->>'match_status',c.data->>'status',''))='completed'
        order by nullif(c.data->>'match_date','')::date desc
        limit 5
      ) c left join public.match_attendance a on a.fixture_id=c.id
    ), '[]'::jsonb)
  );
end;
$function$
```

## 129 — public.sponsor_lead_confirm_receipt(_contribution_id uuid, _received_amount_kes numeric, _status text)

- Result: `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_confirm_receipt(_contribution_id uuid, _received_amount_kes numeric, _status text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'treasurer'=any(private.current_club_roles())) then raise exception 'Treasurer or admin required'; end if;
 if _received_amount_kes<0 or _status not in ('pledged','part_received','received','cancelled') then raise exception 'Invalid receipt details'; end if;
 update private.sponsor_contributions set received_amount_kes=_received_amount_kes,receipt_status=_status,treasurer_confirmed_by=auth.uid(),treasurer_confirmed_at=now(),updated_by=auth.uid(),updated_at=now() where id=_contribution_id;
 if not found then raise exception 'Contribution not found'; end if;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data) values(auth.uid(),'sponsor_contributions',_contribution_id,'treasurer_receipt_confirmed',jsonb_build_object('received_amount_kes',_received_amount_kes,'receipt_status',_status));
end $function$
```

## 130 — public.sponsor_lead_create_agreement_upload_url(_agreement_id uuid)

- Result: `text`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_create_agreement_upload_url(_agreement_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin
 if auth.uid() is null or not private.can_access_sponsor_workspace('lead') then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if not exists(select 1 from private.sponsor_agreements where id=_agreement_id) then raise exception 'Agreement not found'; end if;
 return _agreement_id::text;
end $function$
```
