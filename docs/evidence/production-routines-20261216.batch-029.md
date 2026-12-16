# Production routine evidence — batch 029

- Project: `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog extraction; ordinals 136–140 of 166; ordered by schema, routine name, identity arguments, OID.
- Captured full `pg_get_functiondef`, owner, language, kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Schemas: `public`, `private`. No production writes, grants, revokes, or migrations.

## 136 — public.sponsor_lead_save_record(_table text, _id uuid, _data jsonb, _reason text)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_save_record(_table text, _id uuid, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; lead boolean; result_id uuid; old_j jsonb; new_j jsonb; cols text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid()); lead:=admin or 'chairman'=any(r) or 'sponsor_lead'=any(r);
 if not lead then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if _table not in ('sponsor_prospects','sponsor_packages','sponsor_agreements','sponsor_contributions','sponsor_benefit_delivery','sponsor_communications','sponsor_role_requests') then raise exception 'Unsupported sponsor table'; end if;
 if _data is null or jsonb_typeof(_data)<>'object' then raise exception 'Expected JSON object'; end if;
 if admin and _id is not null and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Admin override reason required'; end if;
 if _table='sponsor_contributions' and not (admin or 'treasurer'=any(r)) and _data ?| array['receipt_status','received_amount_kes','treasurer_confirmed_by','treasurer_confirmed_at'] then raise exception 'Sponsor Lead cannot set or confirm receipt fields'; end if;
 -- Dynamic SQL is restricted to an allowlisted table and explicit JSON keys.
 if _id is null then
  if _table='sponsor_prospects' then insert into private.sponsor_prospects(sponsor_name,sponsor_category,stage,contact_person,phone,email,next_follow_up,notes,created_by,updated_by) values(_data->>'sponsor_name',coalesce(_data->>'sponsor_category',''),coalesce(_data->>'stage','identified'),_data->>'contact_person',_data->>'phone',_data->>'email',nullif(_data->>'next_follow_up','')::date,coalesce(_data->>'notes',''),auth.uid(),auth.uid()) returning id into result_id;
  elsif _table='sponsor_packages' then insert into private.sponsor_packages(name,tier,benefits,price_kes,in_kind_value,duration,created_by,updated_by) values(_data->>'name',_data->>'tier',coalesce(_data->>'benefits',''),nullif(_data->>'price_kes','')::numeric,_data->>'in_kind_value',coalesce(_data->>'duration',''),auth.uid(),auth.uid()) returning id into result_id;
  elsif _table='sponsor_agreements' then insert into private.sponsor_agreements(sponsor_record_id,sponsor_name,package_id,start_date,end_date,amount_kes,in_kind_value,payment_schedule,obligations,signed_document_path,created_by,updated_by) values(nullif(_data->>'sponsor_record_id','')::uuid,_data->>'sponsor_name',nullif(_data->>'package_id','')::uuid,nullif(_data->>'start_date','')::date,nullif(_data->>'end_date','')::date,nullif(_data->>'amount_kes','')::numeric,_data->>'in_kind_value',coalesce(_data->>'payment_schedule',''),coalesce(_data->>'obligations',''),_data->>'signed_document_path',auth.uid(),auth.uid()) returning id into result_id;
  elsif _table='sponsor_contributions' then insert into private.sponsor_contributions(agreement_id,sponsor_name,contribution_kind,pledged_amount_kes,in_kind_description,created_by,updated_by) values(nullif(_data->>'agreement_id','')::uuid,_data->>'sponsor_name',_data->>'contribution_kind',nullif(_data->>'pledged_amount_kes','')::numeric,_data->>'in_kind_description',auth.uid(),auth.uid()) returning id into result_id;
  elsif _table='sponsor_benefit_delivery' then insert into private.sponsor_benefit_delivery(agreement_id,sponsor_name,benefit_key,description,is_done,proof_url,completed_at,completed_by,created_by,updated_by) values(nullif(_data->>'agreement_id','')::uuid,_data->>'sponsor_name',_data->>'benefit_key',_data->>'description',coalesce((_data->>'is_done')::boolean,false),_data->>'proof_url',case when coalesce((_data->>'is_done')::boolean,false) then now() end,case when coalesce((_data->>'is_done')::boolean,false) then auth.uid() end,auth.uid(),auth.uid()) returning id into result_id;
  elsif _table='sponsor_communications' then insert into private.sponsor_communications(sponsor_name,communication_type,occurred_on,summary,next_step,next_step_date,created_by,updated_by) values(_data->>'sponsor_name',_data->>'communication_type',coalesce(nullif(_data->>'occurred_on','')::date,current_date),_data->>'summary',_data->>'next_step',nullif(_data->>'next_step_date','')::date,auth.uid(),auth.uid()) returning id into result_id;
  else insert into private.sponsor_role_requests(sponsor_name,target_role,request_type,title,details,created_by,updated_by) values(_data->>'sponsor_name',_data->>'target_role',_data->>'request_type',_data->>'title',coalesce(_data->>'details',''),auth.uid(),auth.uid()) returning id into result_id; end if;
  insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data) values(auth.uid(),_table,result_id,'created',_data);
 else
  -- Updates use the same allowlisted columns, with role and record ownership checked in SQL.
  if _table='sponsor_prospects' then select to_jsonb(x) into old_j from private.sponsor_prospects x where id=_id for update; update private.sponsor_prospects set sponsor_name=coalesce(_data->>'sponsor_name',sponsor_name),sponsor_category=case when _data ? 'sponsor_category' then coalesce(_data->>'sponsor_category','') else sponsor_category end,stage=coalesce(_data->>'stage',stage),contact_person=coalesce(_data->>'contact_person',contact_person),phone=coalesce(_data->>'phone',phone),email=coalesce(_data->>'email',email),next_follow_up=case when _data ? 'next_follow_up' then nullif(_data->>'next_follow_up','')::date else next_follow_up end,notes=coalesce(_data->>'notes',notes) where id=_id returning to_jsonb(sponsor_prospects),id into new_j,result_id;
  elsif _table='sponsor_packages' then select to_jsonb(x) into old_j from private.sponsor_packages x where id=_id for update; update private.sponsor_packages set name=coalesce(_data->>'name',name),tier=coalesce(_data->>'tier',tier),benefits=coalesce(_data->>'benefits',benefits),price_kes=case when _data ? 'price_kes' then nullif(_data->>'price_kes','')::numeric else price_kes end,in_kind_value=case when _data ? 'in_kind_value' then _data->>'in_kind_value' else in_kind_value end,duration=coalesce(_data->>'duration',duration) where id=_id returning to_jsonb(sponsor_packages),id into new_j,result_id;
  elsif _table='sponsor_agreements' then select to_jsonb(x) into old_j from private.sponsor_agreements x where id=_id for update; update private.sponsor_agreements set sponsor_name=coalesce(_data->>'sponsor_name',sponsor_name),package_id=case when _data ? 'package_id' then nullif(_data->>'package_id','')::uuid else package_id end,start_date=case when _data ? 'start_date' then nullif(_data->>'start_date','')::date else start_date end,end_date=case when _data ? 'end_date' then nullif(_data->>'end_date','')::date else end_date end,amount_kes=case when _data ? 'amount_kes' then nullif(_data->>'amount_kes','')::numeric else amount_kes end,in_kind_value=case when _data ? 'in_kind_value' then _data->>'in_kind_value' else in_kind_value end,payment_schedule=coalesce(_data->>'payment_schedule',payment_schedule),obligations=coalesce(_data->>'obligations',obligations),signed_document_path=case when _data ? 'signed_document_path' then _data->>'signed_document_path' else signed_document_path end where id=_id returning to_jsonb(sponsor_agreements),id into new_j,result_id;
  elsif _table='sponsor_contributions' then select to_jsonb(x) into old_j from private.sponsor_contributions x where id=_id for update; update private.sponsor_contributions set sponsor_name=coalesce(_data->>'sponsor_name',sponsor_name),contribution_kind=coalesce(_data->>'contribution_kind',contribution_kind),pledged_amount_kes=case when _data ? 'pledged_amount_kes' then nullif(_data->>'pledged_amount_kes','')::numeric else pledged_amount_kes end,in_kind_description=case when _data ? 'in_kind_description' then _data->>'in_kind_description' else in_kind_description end where id=_id returning to_jsonb(sponsor_contributions),id into new_j,result_id;
  elsif _table='sponsor_benefit_delivery' then select to_jsonb(x) into old_j from private.sponsor_benefit_delivery x where id=_id for update; update private.sponsor_benefit_delivery set sponsor_name=coalesce(_data->>'sponsor_name',sponsor_name),benefit_key=coalesce(_data->>'benefit_key',benefit_key),description=coalesce(_data->>'description',description),is_done=coalesce((_data->>'is_done')::boolean,is_done),proof_url=case when _data ? 'proof_url' then _data->>'proof_url' else proof_url end,completed_at=case when coalesce((_data->>'is_done')::boolean,is_done) then coalesce(completed_at,now()) else null end,completed_by=case when coalesce((_data->>'is_done')::boolean,is_done) then coalesce(completed_by,auth.uid()) else null end where id=_id returning to_jsonb(sponsor_benefit_delivery),id into new_j,result_id;
  elsif _table='sponsor_communications' then select to_jsonb(x) into old_j from private.sponsor_communications x where id=_id for update; update private.sponsor_communications set sponsor_name=coalesce(_data->>'sponsor_name',sponsor_name),communication_type=coalesce(_data->>'communication_type',communication_type),occurred_on=coalesce(nullif(_data->>'occurred_on','')::date,occurred_on),summary=coalesce(_data->>'summary',summary),next_step=case when _data ? 'next_step' then _data->>'next_step' else next_step end,next_step_date=case when _data ? 'next_step_date' then nullif(_data->>'next_step_date','')::date else next_step_date end where id=_id returning to_jsonb(sponsor_communications),id into new_j,result_id;
  else select to_jsonb(x) into old_j from private.sponsor_role_requests x where id=_id for update; update private.sponsor_role_requests set sponsor_name=case when _data ? 'sponsor_name' then _data->>'sponsor_name' else sponsor_name end,target_role=coalesce(_data->>'target_role',target_role),request_type=coalesce(_data->>'request_type',request_type),title=coalesce(_data->>'title',title),details=coalesce(_data->>'details',details),status=coalesce(_data->>'status',status) where id=_id returning to_jsonb(sponsor_role_requests),id into new_j,result_id; end if;
  if result_id is null then raise exception 'Record not found'; end if;
  insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason) values(auth.uid(),_table,_id,case when admin then 'admin_override' else 'updated' end,old_j,new_j,nullif(btrim(_reason),''));
 end if;
 return result_id;
end $function$
```

## 137 — public.sponsor_lead_set_user_link(_user_id uuid, _sponsor_record_id uuid, _link boolean, _reason text)

- Result `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_set_user_link(_user_id uuid, _sponsor_record_id uuid, _link boolean, _reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_roles text[]; v_link_id uuid; v_old jsonb; v_new jsonb;
begin
 if v_actor is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then
   raise exception 'Sponsor Lead or Platform Admin required' using errcode='42501';
 end if;
 if _user_id is null or _user_id=v_actor then raise exception 'Choose a different sponsor account' using errcode='22023'; end if;
 if length(btrim(coalesce(_reason,'')))<3 or length(_reason)>1000 then raise exception 'A reason of 3 to 1000 characters is required' using errcode='22023'; end if;
 select coalesce(array_agg(role_key),array[]::text[]) into v_roles from private.role_assignments where user_id=_user_id and active;
 if not ('sponsor'=any(v_roles)) then raise exception 'Target account must have the Sponsor role' using errcode='22023'; end if;
 if not exists(select 1 from private.account_access aa join auth.users u on u.id=aa.user_id
   where aa.user_id=_user_id and aa.status='approved' and u.email_confirmed_at is not null) then
   raise exception 'Target account must be email-verified and approved' using errcode='22023';
 end if;
 select to_jsonb(l) into v_old from private.sponsor_user_links l where l.user_id=_user_id and l.active for update;
 if not _link then
   if v_old is null then raise exception 'No active sponsor link exists for this user'; end if;
   update private.sponsor_user_links set active=false,unlinked_by=v_actor,unlinked_at=now(),reason=btrim(_reason)
    where user_id=_user_id and active returning id into v_link_id;
   v_new:=jsonb_build_object('active',false,'sponsor_record_id',v_old->>'sponsor_record_id');
 else
   if _sponsor_record_id is null then raise exception 'Choose a sponsor record'; end if;
   if not exists(select 1 from private.club_records c where c.id=_sponsor_record_id and c.record_type='sponsor' and c.publication_status='approved') then
     raise exception 'Sponsor record must be approved before linking'; end if;
   if v_old is not null then
     update private.sponsor_user_links set active=false,unlinked_by=v_actor,unlinked_at=now(),reason=btrim(_reason)
     where user_id=_user_id and active;
   end if;
   insert into private.sponsor_user_links(user_id,sponsor_record_id,active,linked_by,reason)
   values(_user_id,_sponsor_record_id,true,v_actor,btrim(_reason)) returning id into v_link_id;
   v_new:=jsonb_build_object('active',true,'sponsor_record_id',_sponsor_record_id);
 end if;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(v_actor,'sponsor_user_links',v_link_id,case when private.is_active_platform_admin(v_actor) then case when _link then 'admin_override_sponsor_user_linked_or_changed' else 'admin_override_sponsor_user_unlinked' end else case when _link then 'sponsor_user_linked_or_changed' else 'sponsor_user_unlinked' end end,v_old,v_new,btrim(_reason));
 return jsonb_build_object('ok',true,'link_id',v_link_id,'active',_link,'sponsor_record_id',case when _link then _sponsor_record_id else null end);
end $function$
```

## 138 — public.sponsor_mockup_set_status(_id uuid, _status text, _reason text)

- Result `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_mockup_set_status(_id uuid, _status text, _reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()) or 'sponsor_lead'=any(private.current_club_roles())) then raise exception 'Sponsor Lead, Chairman or Platform Admin required' using errcode='42501'; end if;
 if _status not in ('draft','approved','archived') or char_length(btrim(coalesce(_reason,'')))<3 or char_length(_reason)>1000 then raise exception 'Valid status and reason required' using errcode='22023'; end if;
 update public.sponsor_mockups set status=_status,updated_at=now(),updated_by=auth.uid(),approved_by=case when _status='approved' then auth.uid() else null end,approved_at=case when _status='approved' then now() else null end where id=_id;
 if not found then raise exception 'Mockup not found' using errcode='P0002'; end if;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_mockups',_id,'sponsor_mockup_status_changed','{}'::jsonb,jsonb_build_object('status',_status),btrim(_reason));
end $function$
```

## 139 — public.sponsor_packages_seed_starters()

- Result `integer`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_packages_seed_starters()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r text[];
  admin boolean;
  n integer := 0;
  item jsonb;
  starters jsonb := jsonb_build_array(
    jsonb_build_object('name','Kit Sponsor Package','tier','kit','benefits','Logo on the match shirt at [placement]; mention in match announcements and club posts; logo on the club website''s sponsors page; recognition at club events; photos of the team in the sponsor''s kit for their own use.'),
    jsonb_build_object('name','Match Day Sponsor Package','tier','match_day','benefits','Match named after the sponsor; sponsor banner at the pitch at [placement]; sponsor announced at the match; mentions in pre-match and post-match social posts; logo on the sponsors page and fixtures listing; photo with the team; agreed promotion or product display at the match.'),
    jsonb_build_object('name','Training Sponsor Package','tier','training','benefits','Sponsor name or logo on the training kit or bibs at [placement]; recognition as the club''s training partner on the website; thank-you posts on social media at [frequency]; invitation to a training session; photo with the team.'),
    jsonb_build_object('name','Website and Social Media Package','tier','website_social','benefits','Logo and link on the club website''s sponsors page; sponsor feature post on social media at [frequency]; sponsor mention in match result posts; sponsor logo on match graphics.'),
    jsonb_build_object('name','Community Partner Package','tier','community_partner','benefits','Recognition as a community partner on the website; thank-you posts on social media at [frequency]; name or logo on the partners board at [location]; mention in match announcements; invitation to selected matches and events; agreed community activity with the club.'),
    jsonb_build_object('name','Custom Package','tier','other','benefits','[List the benefits agreed for this sponsor.]')
  );
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  r := private.current_club_roles();
  admin := private.is_active_platform_admin(auth.uid());
  if not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) then
    raise exception 'Sponsor Lead, Chairman or admin required';
  end if;
  perform pg_advisory_xact_lock(hashtext('timau_union_fc_sponsor_starter_packages'));
  for item in select value from jsonb_array_elements(starters)
  loop
    if not exists (
      select 1 from private.sponsor_packages p
      where lower(btrim(p.name))=lower(btrim(item->>'name'))
    ) then
      insert into private.sponsor_packages(name,tier,benefits,price_kes,in_kind_value,duration,status,created_by,updated_by)
      values(item->>'name',item->>'tier',item->>'benefits',null,null,'','draft',auth.uid(),auth.uid());
      n := n + 1;
      insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data)
      select auth.uid(),'sponsor_packages',p.id,'starter_created',to_jsonb(p)
      from private.sponsor_packages p where lower(btrim(p.name))=lower(btrim(item->>'name'));
    end if;
  end loop;
  return n;
end $function$
```

## 140 — public.sponsor_page_content_get()

- Result `jsonb`; owner `postgres`; language `sql`; kind `f`; SECURITY DEFINER `true`; volatility `s`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_page_content_get()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select content from public.sponsor_page_content where singleton=true
$function$
```
