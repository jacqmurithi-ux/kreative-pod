# Production routine evidence — batch 031

- Project: `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog extraction; ordinals 146–150 of 166; ordered by schema, routine name, identity arguments, OID.
- Captured full `pg_get_functiondef`, owner, language, kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Schemas: `public`, `private`. No production writes, grants, revokes, or migrations.

## 146 — public.sponsor_proposal_set_status(_id uuid, _status text, _reason text)

- Result `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_proposal_set_status(_id uuid, _status text, _reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 r text[];
 admin boolean;
 chairman boolean;
 old_j jsonb;
 new_j jsonb;
 rid uuid;
 current_status text;
begin
 if auth.uid() is null then
  raise exception 'Authentication required';
 end if;

 r:=private.current_club_roles();
 admin:=private.is_active_platform_admin(auth.uid());
 chairman:=admin or 'chairman'=any(r);

 if not private.sponsor_eval_can_manage() then
  raise exception 'Sponsor Lead, Chairman or admin required';
 end if;
 if _status not in ('approved','sent','accepted','declined') then
  raise exception 'Invalid proposal status';
 end if;
 if not chairman then
  raise exception 'Chairman or admin approval required';
 end if;
 if admin and length(btrim(coalesce(_reason,'')))<3 then
  raise exception 'Admin override reason required';
 end if;

 select to_jsonb(p),p.status
 into old_j,current_status
 from private.sponsor_proposals p
 where p.id=_id
 for update;

 if old_j is null then
  raise exception 'Proposal not found';
 end if;

 -- State machine: draft -> approved -> sent -> accepted|declined.
 -- No privileged role can skip a state. Admin actions require and retain an audit reason.
 if _status in ('approved','sent') and coalesce(old_j->>'content_html','') ~ E'\\[[^][]+\\]' then
  raise exception 'Cannot approve or send this proposal while bracketed placeholders remain';
 end if;
 if _status='approved' and current_status not in ('draft','approved') then
  raise exception 'Only a draft proposal can be approved';
 end if;
 if _status='sent' and current_status<>'approved' then
  raise exception 'Proposal must be approved before it can be marked sent';
 end if;
 if _status in ('accepted','declined') and current_status<>'sent' then
  raise exception 'Proposal must be marked sent before recording sponsor response';
 end if;

 update private.sponsor_proposals
 set status=_status,
     approved_by=case when _status='approved' then auth.uid() else approved_by end,
     approved_at=case when _status='approved' then now() else approved_at end,
     sent_at=case when _status='sent' then now() else sent_at end,
     sent_by=case when _status='sent' then auth.uid() else sent_by end,
     updated_by=auth.uid(),
     updated_at=now()
 where id=_id;

 if _status='accepted' then
  update private.sponsor_proposals p
  set agreement_id=coalesce(
   p.agreement_id,
   (select a.id
    from private.sponsor_agreements a
    where a.sponsor_name=(
      select sp.sponsor_name
      from private.sponsor_prospects sp
      where sp.id=p.prospect_id
    )
    and a.package_id is not distinct from p.package_id
    order by a.created_at desc
    limit 1)
  )
  where p.id=_id;

  if not exists(
   select 1 from private.sponsor_proposals p
   where p.id=_id and p.agreement_id is not null
  ) then
   insert into private.sponsor_agreements
    (sponsor_name,package_id,amount_kes,obligations,payment_schedule,status,created_by,updated_by)
   select sp.sponsor_name,p.package_id,p.amount_kes,'','',
          'draft',auth.uid(),auth.uid()
   from private.sponsor_proposals p
   join private.sponsor_prospects sp on sp.id=p.prospect_id
   where p.id=_id
   returning id into rid;

   update private.sponsor_proposals set agreement_id=rid where id=_id;
  end if;
 end if;

 select to_jsonb(p) into new_j
 from private.sponsor_proposals p
 where p.id=_id;

 insert into private.sponsor_workspace_audit
  (actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values
  (auth.uid(),'sponsor_proposals',_id,
   case when admin then 'admin_override' else 'proposal_status_changed' end,
   old_j,new_j,
   case when admin then btrim(_reason) else nullif(btrim(_reason),'') end);
end
$function$
```

## 147 — public.sponsor_public_settings_save(_record_id uuid, _show_on_public_wall boolean, _fan_offer_enabled boolean, _fan_offer_text text, _public_description text)

- Result `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_public_settings_save(_record_id uuid, _show_on_public_wall boolean, _fan_offer_enabled boolean, _fan_offer_text text DEFAULT ''::text, _public_description text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_before jsonb;
begin
 if auth.uid() is null or not (
   private.is_active_platform_admin(auth.uid()) or
   'sponsor_lead'=any(private.current_club_roles())
 ) then
   raise exception 'Not authorised to update public sponsor settings.' using errcode='42501';
 end if;
 if _record_id is null or not exists (
   select 1 from private.club_records c where c.id=_record_id and c.record_type='sponsor'
 ) then
   raise exception 'Choose a valid sponsor record.' using errcode='22023';
 end if;
 if char_length(coalesce(_fan_offer_text,''))>1000 or char_length(coalesce(_public_description,''))>3000 then
   raise exception 'Public sponsor text is too long.' using errcode='22023';
 end if;
 if coalesce(_fan_offer_enabled,false) and char_length(btrim(coalesce(_fan_offer_text,'')))=0 then
   raise exception 'Enter the approved public offer text or disable the offer.' using errcode='22023';
 end if;
 select to_jsonb(s) into v_before from public.sponsor_public_settings s where s.sponsor_record_id=_record_id for update;
 insert into public.sponsor_public_settings(sponsor_record_id,show_on_public_wall,fan_offer_enabled,fan_offer_text,public_description,updated_at,updated_by)
 values(_record_id,coalesce(_show_on_public_wall,false),coalesce(_fan_offer_enabled,false),coalesce(_fan_offer_text,''),coalesce(_public_description,''),now(),auth.uid())
 on conflict(sponsor_record_id) do update set
  show_on_public_wall=excluded.show_on_public_wall,
  fan_offer_enabled=excluded.fan_offer_enabled,
  fan_offer_text=excluded.fan_offer_text,
  public_description=excluded.public_description,
  updated_at=excluded.updated_at,
  updated_by=excluded.updated_by;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_public_settings',_record_id,'sponsor_public_settings_updated',v_before,jsonb_build_object('show_on_public_wall',coalesce(_show_on_public_wall,false),'fan_offer_enabled',coalesce(_fan_offer_enabled,false),'fan_offer_text',coalesce(_fan_offer_text,''),'public_description',coalesce(_public_description,'')),'Public display settings updated');
end $function$
```

## 148 — public.sponsor_template_save(_name text, _kind text, _sections jsonb)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_template_save(_name text, _kind text, _sections jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; rid uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if length(btrim(coalesce(_name,'')))<2 or _kind not in ('kit_sponsor','match_day_sponsor','community_partner','custom') or jsonb_typeof(_sections)<>'object' then raise exception 'Valid template name, kind and sections required'; end if;
 if lower(btrim(_name)) in ('kit sponsor proposal','match day sponsor proposal','community partner proposal','custom sponsor proposal') and not (admin or 'sponsor_lead'=any(r)) then
   raise exception 'Only Sponsor Lead or admin can create these restricted starter templates';
 end if;
 if exists(select 1 from private.sponsor_proposal_templates t where lower(btrim(t.name))=lower(btrim(_name))) then raise exception 'A template with this name already exists. Choose a unique name.'; end if;
 insert into private.sponsor_proposal_templates(name,template_kind,sections,is_starter,status,created_by,updated_by)
 values(btrim(_name),_kind,_sections,false,'draft',auth.uid(),auth.uid()) returning id into rid;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data)
 values(auth.uid(),'sponsor_proposal_templates',rid,'template_created',jsonb_build_object('name',_name,'template_kind',_kind,'sections',_sections,'status','draft'));
 return rid;
end $function$
```

## 149 — public.sponsor_template_update(_id uuid, _name text, _kind text, _sections jsonb, _reason text)

- Result `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_template_update(_id uuid, _name text, _kind text, _sections jsonb, _reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; old_j jsonb; new_j jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if admin and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Admin override reason required'; end if;
 select to_jsonb(t) into old_j from private.sponsor_proposal_templates t where id=_id for update;
 if old_j is null then raise exception 'Template not found'; end if;
 if (lower(btrim(coalesce(old_j->>'name',''))) in ('kit sponsor proposal','match day sponsor proposal','community partner proposal','custom sponsor proposal') or lower(btrim(coalesce(_name,''))) in ('kit sponsor proposal','match day sponsor proposal','community partner proposal','custom sponsor proposal') or (coalesce((old_j->>'is_starter')::boolean,false) and old_j->>'template_kind'='custom'))
    and not (admin or 'sponsor_lead'=any(r)) then
   raise exception 'Only Sponsor Lead or admin can view or edit these restricted starter templates';
 end if;
 if exists(select 1 from private.sponsor_proposal_templates t where lower(btrim(t.name))=lower(btrim(_name)) and t.id<>_id) then raise exception 'A template with this name already exists. Choose a unique name.'; end if;
 update private.sponsor_proposal_templates set name=btrim(_name),template_kind=_kind,sections=_sections,updated_by=auth.uid(),updated_at=now() where id=_id;
 select to_jsonb(t) into new_j from private.sponsor_proposal_templates t where id=_id;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_proposal_templates',_id,case when admin then 'admin_override' else 'template_updated' end,old_j,new_j,_reason);
end $function$
```

## 150 — public.submit_sponsor_enquiry(p_name text, p_email text, p_business text, p_phone text, p_interests text[], p_message text, p_news_opt_in boolean, p_website_confirm text, p_form_started_ms bigint)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.submit_sponsor_enquiry(p_name text, p_email text, p_business text, p_phone text, p_interests text[], p_message text DEFAULT NULL::text, p_news_opt_in boolean DEFAULT false, p_website_confirm text DEFAULT ''::text, p_form_started_ms bigint DEFAULT 0)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid; v_ms bigint;
begin
 v_ms:=floor(extract(epoch from clock_timestamp())*1000)::bigint;
 if coalesce(p_website_confirm,'')<>'' then raise exception 'Unable to submit this form.' using errcode='22023'; end if;
 if p_form_started_ms<=0 or v_ms-p_form_started_ms<2500 or v_ms-p_form_started_ms>86400000 then raise exception 'Please review the form and try again.' using errcode='22023'; end if;
 if char_length(btrim(coalesce(p_name,''))) not between 2 and 120 or char_length(btrim(coalesce(p_email,''))) not between 5 and 254 or p_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}$' or char_length(btrim(coalesce(p_business,''))) not between 2 and 160 or char_length(coalesce(p_phone,''))>40 or char_length(coalesce(p_message,''))>2000 or coalesce(cardinality(p_interests),0) not between 1 and 6 or not(p_interests <@ array['Kit','Match day','Training','Website / social','Community partner','Other']::text[]) then raise exception 'Please check the required fields and selected interests.' using errcode='22023'; end if;
 -- Serialize submissions per normalized email to prevent concurrent requests bypassing the per-email limit.
 perform pg_advisory_xact_lock(hashtextextended(lower(btrim(p_email)),0));
 if (select count(*) from public.sponsor_enquiries e
     where lower(e.email)=lower(btrim(p_email))
       and e.created_at > clock_timestamp()-interval '15 minutes') >= 3 then
   raise exception 'Too many submissions for this email. Please try again in 15 minutes.' using errcode='P0001';
 end if;
 insert into public.sponsor_enquiries(name,email,business,phone,interests,message,news_opt_in,status) values(btrim(p_name),lower(btrim(p_email)),btrim(p_business),nullif(btrim(coalesce(p_phone,'')),''),p_interests,nullif(btrim(coalesce(p_message,'')),''),coalesce(p_news_opt_in,false),'new') returning id into v_id;
 return v_id;
end $function$
```
