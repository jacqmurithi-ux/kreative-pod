# Production routine evidence — batch 026

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL baseline: 17.11
- Extraction: read-only catalog query
- Ordinals: 121–125 of 166
- Ordering: schema, routine name, identity arguments, OID
- Captured: full `pg_get_functiondef`, owner, language, routine kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Query filter: schemas `public` and `private`.
- No production writes, grants, revokes, or migrations executed.

## 121 — public.social_sponsor_posts()

- Result: `TABLE(id uuid, title text, channel text, planned_for date, posted_at date, post_url text, post_type text, views bigint, reach bigint, likes bigint, comments bigint, shares bigint, saves bigint, link_clicks bigint, captured_on date)`
- Owner: `postgres`; language: `sql`; kind: `f`; SECURITY DEFINER: `true`; volatility: `s`; strict: `false`; parallel: `u`; config: `search_path=""`
- Raw ACL: `{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.social_sponsor_posts()
 RETURNS TABLE(id uuid, title text, channel text, planned_for date, posted_at date, post_url text, post_type text, views bigint, reach bigint, likes bigint, comments bigint, shares bigint, saves bigint, link_clicks bigint, captured_on date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id, p.title, p.channel, p.planned_for, p.posted_at, p.post_url, p.post_type,
         coalesce(s.views, 0)::bigint, coalesce(s.reach, 0)::bigint,
         coalesce(s.likes, 0)::bigint, coalesce(s.comments, 0)::bigint,
         coalesce(s.shares, 0)::bigint, coalesce(s.saves, 0)::bigint,
         coalesce(s.link_clicks, 0)::bigint, s.captured_on
  from public.social_posts p
  left join public.social_post_stats s on s.post_id = p.id
  where auth.uid() is not null
    and 'sponsor' = any(private.current_club_roles())
    and p.sponsor_id = private.current_sponsor_record_id()
    and p.status = 'posted'
  order by p.posted_at desc nulls last, p.planned_for desc nulls last;
$function$
```

## 122 — public.social_stats_touch_updated_at()

- Result: `trigger`
- Owner: `postgres`; language: `plpgsql`; kind: `f`; SECURITY DEFINER: `false`; volatility: `v`; strict: `false`; parallel: `u`; config: `search_path=""`
- Raw ACL: `{postgres=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.social_stats_touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$
```

## 123 — public.sponsor_enquiry_set_status(_enquiry_id uuid, _status text, _reason text, _sponsor_record_id uuid)

- Result: `void`
- Owner: `postgres`; language: `plpgsql`; kind: `f`; SECURITY DEFINER: `true`; volatility: `v`; strict: `false`; parallel: `u`; config: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_enquiry_set_status(_enquiry_id uuid, _status text, _reason text, _sponsor_record_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_before text; v_before_record uuid;
begin
 if v_actor is null or not (
   private.is_active_platform_admin(v_actor) or
   'sponsor_lead'=any(private.current_club_roles()) or
   'chairman'=any(private.current_club_roles())
 ) then
   raise exception 'Sponsor Lead, Chairman or Platform Admin required' using errcode='42501';
 end if;
 if _enquiry_id is null or _status is null or _status not in ('new','contacted','in_discussion','agreement_reached','account_setup','linked') then
   raise exception 'Choose a valid enquiry and status.' using errcode='22023';
 end if;
 if char_length(btrim(coalesce(_reason,'')))<3 or char_length(_reason)>1000 then
   raise exception 'A reason of 3 to 1000 characters is required.' using errcode='22023';
 end if;
 select status,linked_sponsor_record_id into v_before,v_before_record from public.sponsor_enquiries where id=_enquiry_id for update;
 if not found then raise exception 'Sponsorship enquiry not found.' using errcode='P0002'; end if;
 if _status='linked' then
   if _sponsor_record_id is null or not exists(select 1 from private.club_records c where c.id=_sponsor_record_id and c.record_type='sponsor' and c.publication_status='approved') then
     raise exception 'Choose an approved sponsor record that is already linked to an active Sponsor account.' using errcode='22023';
   end if;
   if not exists(select 1 from private.sponsor_user_links l where l.sponsor_record_id=_sponsor_record_id and l.active) then
     raise exception 'Link an approved, verified Sponsor account to this record before marking the enquiry Linked.' using errcode='22023';
   end if;
 elsif _sponsor_record_id is not null then
   raise exception 'A sponsor record can only be supplied when status is Linked.' using errcode='22023';
 end if;
 update public.sponsor_enquiries set status=_status,
   linked_sponsor_record_id=case when _status='linked' then _sponsor_record_id else null end,
   contacted_at=case when _status='contacted' then coalesce(contacted_at,now()) else contacted_at end
 where id=_enquiry_id;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(v_actor,'sponsor_enquiries',_enquiry_id,'sponsor_enquiry_status_changed',
   jsonb_build_object('status',v_before,'linked_sponsor_record_id',v_before_record),jsonb_build_object('status',_status,'linked_sponsor_record_id',case when _status='linked' then _sponsor_record_id else null end),btrim(_reason));
end $function$
```

## 124 — public.sponsor_eval_approve_risky(_evaluation_id uuid, _approve boolean, _reason text)

- Result: `void`
- Owner: `postgres`; language: `plpgsql`; kind: `f`; SECURITY DEFINER: `true`; volatility: `v`; strict: `false`; parallel: `u`; config: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_eval_approve_risky(_evaluation_id uuid, _approve boolean, _reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; old_j jsonb; new_j jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not (admin or 'chairman'=any(r)) then raise exception 'Chairman or admin required'; end if;
 if length(btrim(coalesce(_reason,'')))<3 then raise exception 'Approval/decline reason required'; end if;
 select to_jsonb(e) into old_j from private.sponsor_prospect_evaluations e where id=_evaluation_id for update;
 if old_j is null or coalesce((old_j->>'approval_requested')::boolean,false) is not true then raise exception 'No pending risk approval found'; end if;
 update private.sponsor_prospect_evaluations set decision=case when _approve then 'pursue' else 'hold' end,decision_reason=coalesce(old_j->>'decision_reason','')||' | Chairman: '||_reason,approval_requested=false,chairman_approved_by=case when _approve then auth.uid() end,chairman_approved_at=case when _approve then now() end where id=_evaluation_id;
 select to_jsonb(e) into new_j from private.sponsor_prospect_evaluations e where id=_evaluation_id;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason) values(auth.uid(),'sponsor_prospect_evaluations',_evaluation_id,case when admin then 'admin_override' else 'chairman_risk_decision' end,old_j,new_j,_reason);
end $function$
```

## 125 — public.sponsor_eval_get_workspace()

- Result: `jsonb`
- Owner: `postgres`; language: `plpgsql`; kind: `f`; SECURITY DEFINER: `true`; volatility: `v`; strict: `false`; parallel: `u`; config: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_eval_get_workspace()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; lead boolean; chairman boolean; treasurer boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 chairman:=admin or 'chairman'=any(r); lead:=chairman or 'sponsor_lead'=any(r); treasurer:=chairman or 'treasurer'=any(r);
 if not (lead or treasurer) then raise exception 'Sponsor Lead, Chairman, Treasurer or admin required'; end if;
 return jsonb_build_object(
 'is_admin',admin,'is_chairman',chairman,
 'settings',case when chairman then (select to_jsonb(s) from private.sponsor_evaluation_settings s where id=true) else '{}'::jsonb end,
 'evaluations',case when lead then coalesce((select jsonb_agg(to_jsonb(e) order by e.evaluated_at desc) from private.sponsor_prospect_evaluations e),'[]'::jsonb) else '[]'::jsonb end,
 'templates',case when lead then coalesce((select jsonb_agg(to_jsonb(t) order by t.is_starter desc,t.name) from private.sponsor_proposal_templates t where (lower(btrim(t.name)) not in ('kit sponsor proposal','match day sponsor proposal','community partner proposal','custom sponsor proposal') and not (t.is_starter and t.template_kind='custom')) or admin or 'sponsor_lead'=any(r)),'[]'::jsonb) else '[]'::jsonb end,
 'proposals',case when lead then coalesce((select jsonb_agg(to_jsonb(p) order by p.updated_at desc) from private.sponsor_proposals p),'[]'::jsonb)
 when treasurer then coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'prospect_id',p.prospect_id,'title',p.title,'amount_kes',p.amount_kes,'status',p.status,'duration',p.duration) order by p.updated_at desc) from private.sponsor_proposals p),'[]'::jsonb) else '[]'::jsonb end,
 'proposal_versions',case when lead then coalesce((select jsonb_agg(to_jsonb(v) order by v.changed_at desc) from private.sponsor_proposal_versions v),'[]'::jsonb) else '[]'::jsonb end
 );
end $function$
```
