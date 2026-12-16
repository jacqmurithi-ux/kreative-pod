# Production routine evidence — batch 030

- Project: `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog extraction; ordinals 141–145 of 166; ordered by schema, routine name, identity arguments, OID.
- Captured full `pg_get_functiondef`, owner, language, kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Schemas: `public`, `private`. No production writes, grants, revokes, or migrations.

## 141 — public.sponsor_page_content_save(_content jsonb)

- Result `void`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_page_content_save(_content jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_before jsonb;
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then
   raise exception 'Sponsor Lead or Platform Admin required to edit the public sponsorship page.' using errcode='42501';
 end if;
 if jsonb_typeof(_content)<>'object' or jsonb_typeof(_content->'packages')<>'array' or jsonb_array_length(_content->'packages')<>6 then
   raise exception 'Provide all six sponsorship packages and page content.' using errcode='22023';
 end if;
 if char_length(coalesce(_content->>'hero_eyebrow','')) not between 1 and 100 or char_length(coalesce(_content->>'hero_title','')) not between 2 and 140 or char_length(coalesce(_content->>'hero_description','')) not between 2 and 700 or char_length(coalesce(_content->>'section_eyebrow','')) not between 1 and 100 or char_length(coalesce(_content->>'section_title','')) not between 2 and 140 or char_length(coalesce(_content->>'section_intro','')) not between 2 and 700 or char_length(coalesce(_content->>'next_title','')) not between 2 and 140 or char_length(coalesce(_content->>'next_description','')) not between 2 and 700 then
   raise exception 'Check required page text and character limits.' using errcode='22023';
 end if;
 if exists(select 1 from jsonb_array_elements(_content->'packages') p where jsonb_typeof(p)<>'object' or coalesce(p->>'key','') not in ('Kit','Match day','Training','Website / social','Community partner','Other') or char_length(coalesce(p->>'title','')) not between 2 and 100 or char_length(coalesce(p->>'description','')) not between 2 and 700 or char_length(coalesce(p->>'benefits','')) not between 2 and 1200 or (coalesce(p->>'image_url','')<>'' and (length(p->>'image_url')>700 or (p->>'image_url') not like 'https://owvvimydkjsjlrmnzvdi.supabase.co/storage/v1/object/public/sponsor-public-mockups/%'))) then
   raise exception 'Each package needs valid text and any image must use the public sponsorship mockup bucket.' using errcode='22023';
 end if;
 if (select count(distinct p->>'key') from jsonb_array_elements(_content->'packages') p)<>6 then raise exception 'Each of the six package types must appear exactly once.' using errcode='22023'; end if;
 select content into v_before from public.sponsor_page_content where singleton=true for update;
 insert into public.sponsor_page_content(singleton,content,updated_at,updated_by) values(true,_content,now(),auth.uid())
 on conflict(singleton) do update set content=excluded.content,updated_at=excluded.updated_at,updated_by=excluded.updated_by;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_page_content',null,'sponsor_public_page_content_updated',v_before,_content,'Public sponsorship page content and package mockups edited from Sponsor Lead workspace');
end $function$
```

## 142 — public.sponsor_portal_get()

- Result `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_portal_get()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_record uuid; v_sponsor jsonb; v_agreements jsonb; v_contributions jsonb; v_benefits jsonb; v_edits jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if not ('sponsor'=any(private.current_club_roles())) then raise exception 'Sponsor role required' using errcode='42501'; end if;
 v_record:=private.current_sponsor_record_id();
 if v_record is null then
   return jsonb_build_object('linked',false,'message','Your account is not yet linked to a sponsor record. Please contact the club''s Sponsor Lead.');
 end if;
 select jsonb_build_object('id',c.id,'name',c.data->>'name','tier',c.data->>'tier','benefits',c.data->>'benefits',
   'support_type',c.data->>'support_type','description',c.data->>'details','website',c.data->>'website',
   'logo_url',c.data->>'logo_url','status',c.publication_status,
   'contact_person',d.contact_person,'contact_email',d.contact_email,'contact_phone',d.contact_phone)
 into v_sponsor from private.club_records c left join private.sponsor_private_details d on d.sponsor_record_id=c.id where c.id=v_record;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'package',p.name,'tier',p.tier,'benefits',p.benefits,
   'start_date',a.start_date,'end_date',a.end_date,'status',a.status,'amount_kes',a.amount_kes,
   'payment_schedule',a.payment_schedule,'signed_document_path',a.signed_document_path,'in_kind_value',a.in_kind_value)
   order by a.start_date desc),'[]'::jsonb)
 into v_agreements from private.sponsor_agreements a left join private.sponsor_packages p on p.id=a.package_id
 where a.sponsor_record_id=v_record and a.status in ('active','expired','renewal_pending','closed');
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'agreement_id',c.agreement_id,'kind',c.contribution_kind,
   'pledged',c.pledged_amount_kes,'in_kind_description',c.in_kind_description,'pledged_on',c.pledged_on,
   'receipt_status',c.receipt_status,'received',c.received_amount_kes,'confirmed_at',c.treasurer_confirmed_at)
   order by c.pledged_on desc),'[]'::jsonb)
 into v_contributions from private.sponsor_contributions c join private.sponsor_agreements a on a.id=c.agreement_id
 where a.sponsor_record_id=v_record;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'agreement_id',b.agreement_id,'benefit_key',b.benefit_key,
   'description',b.description,'done',b.is_done,'proof_url',b.proof_url,'completed_at',b.completed_at)
   order by b.created_at),'[]'::jsonb)
 into v_benefits from private.sponsor_benefit_delivery b join private.sponsor_agreements a on a.id=b.agreement_id
 where a.sponsor_record_id=v_record;
 select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'company_name',e.company_name,'contact_person',e.contact_person,
   'contact_email',e.contact_email,'contact_phone',e.contact_phone,'logo_url',e.logo_url,
   'public_description',e.public_description,'status',e.status,'review_note',e.review_note)
   order by e.created_at desc),'[]'::jsonb)
 into v_edits from private.sponsor_profile_edits e where e.sponsor_record_id=v_record and e.requested_by=auth.uid();
 return jsonb_build_object('linked',true,'sponsor_id',v_record,'sponsor',v_sponsor,
   'agreements',v_agreements,'contributions',v_contributions,'benefits',v_benefits,'profile_edits',v_edits,
   'updates',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'type',c.record_type,'data',c.data,'approved_at',c.approved_at)
    order by c.approved_at desc) from private.club_records c where c.record_type in ('fixture','news') and c.publication_status='approved'),'[]'::jsonb),
   'media_posts',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'copy_text',p.copy_text,'channel',p.channel,'planned_for',p.planned_for,'posted_at',p.posted_at,'post_url',p.post_url)
    order by coalesce(p.posted_at,p.planned_for) desc) from public.social_posts p where p.status in ('approved','posted') and exists(select 1 from private.sponsor_media_shares sh where sh.media_table='social_posts' and sh.media_record_id=p.id and sh.sponsor_record_id=v_record)),'[]'::jsonb),
   'media_photos',coalesce((select jsonb_agg(jsonb_build_object('id',g.id,'caption',g.caption,'image_path',g.image_path,'photo_date',g.photo_date,'alt_text',g.alt_text)
    order by g.photo_date desc) from public.fan_gallery g where g.status='approved' and exists(select 1 from private.sponsor_media_shares sh where sh.media_table='fan_gallery' and sh.media_record_id=g.id and sh.sponsor_record_id=v_record)),'[]'::jsonb),
   'requests',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'title',q.title,'request_type',q.request_type,'details',q.details,'status',q.status,'created_at',q.created_at)
    order by q.created_at desc) from private.sponsor_role_requests q where q.requested_by=auth.uid() and q.sponsor_record_id=v_record),'[]'::jsonb));
end $function$
```

## 143 — public.sponsor_portal_save_details(_company_name text, _contact_person text, _contact_email text, _contact_phone text, _logo_url text, _public_description text)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_portal_save_details(_company_name text, _contact_person text, _contact_email text, _contact_phone text, _logo_url text, _public_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_record uuid; v_id uuid; v_user uuid:=auth.uid();
begin
 if v_user is null or not ('sponsor'=any(private.current_club_roles())) then raise exception 'Sponsor role required' using errcode='42501'; end if;
 v_record:=private.current_sponsor_record_id();
 if v_record is null then raise exception 'Sponsor account is not linked' using errcode='42501'; end if;
 if length(btrim(coalesce(_company_name,'')))<2 or length(_company_name)>240 or length(coalesce(_public_description,''))>3000 then raise exception 'Company name and valid description are required'; end if;
 if length(coalesce(_contact_person,''))>240 or length(coalesce(_contact_email,''))>320 or length(coalesce(_contact_phone,''))>80 then raise exception 'Contact fields exceed the allowed length'; end if;
 if _contact_email is not null and _contact_email !~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'Enter a valid contact email'; end if;
 if _logo_url is not null and (length(_logo_url)>2000 or _logo_url !~* '^https?://') then raise exception 'Logo URL must be an HTTP or HTTPS URL under 2000 characters'; end if;
 insert into private.sponsor_profile_edits(sponsor_record_id,requested_by,company_name,contact_person,contact_email,contact_phone,logo_url,public_description,status)
 values(v_record,v_user,btrim(_company_name),nullif(btrim(_contact_person),''),nullif(btrim(_contact_email),''),nullif(btrim(_contact_phone),''),nullif(btrim(_logo_url),''),coalesce(_public_description,''),'draft')
 returning id into v_id;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data)
 values(v_user,'sponsor_profile_edits',v_id,'sponsor_details_saved_as_draft',jsonb_build_object('sponsor_record_id',v_record,'company_name',_company_name,'status','draft'));
 return v_id;
end $function$
```

## 144 — public.sponsor_portal_submit_request(_type text, _title text, _details text)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_portal_submit_request(_type text, _title text, _details text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_record uuid; v_id uuid; v_user uuid:=auth.uid();
begin
 if v_user is null or not ('sponsor'=any(private.current_club_roles())) then raise exception 'Sponsor role required' using errcode='42501'; end if;
 v_record:=private.current_sponsor_record_id();
 if v_record is null then raise exception 'Sponsor account is not linked' using errcode='42501'; end if;
 if _type not in ('change','report','logo_update','meeting','other') then raise exception 'Invalid request type'; end if;
 if length(btrim(coalesce(_title,'')))<3 or length(_title)>200 or length(coalesce(_details,''))>4000 then raise exception 'Enter a title and keep details under 4000 characters'; end if;
 insert into private.sponsor_role_requests(sponsor_name,sponsor_record_id,requested_by,target_role,request_type,request_category,title,details,status,created_by,updated_by)
 select c.data->>'name',v_record,v_user,'sponsor_lead',_type,_type,btrim(_title),coalesce(_details,''),'submitted',v_user,v_user
 from private.club_records c where c.id=v_record returning id into v_id;
 insert into private.sponsor_portal_notifications(recipient_user_id,sponsor_record_id,request_id,notification_type,title,body)
 select u.id,v_record,v_id,'sponsor_request','New sponsor request: '||btrim(_title),
   'A linked sponsor submitted a '||_type||' request.'
 from auth.users u
 where exists(select 1 from private.role_assignments r where r.user_id=u.id and r.active and r.role_key='sponsor_lead')
 or private.is_active_platform_admin(u.id);
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,after_data)
 values(v_user,'sponsor_role_requests',v_id,'sponsor_submitted_request',jsonb_build_object('sponsor_record_id',v_record,'request_type',_type,'title',_title));
 return v_id;
end $function$
```

## 145 — public.sponsor_proposal_save(_id uuid, _prospect_id uuid, _package_id uuid, _template_id uuid, _title text, _content_html text, _amount_kes numeric, _duration text, _follow_up_date date, _reason text)

- Result `uuid`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_proposal_save(_id uuid, _prospect_id uuid, _package_id uuid, _template_id uuid, _title text, _content_html text, _amount_kes numeric, _duration text, _follow_up_date date, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; rid uuid; old_j jsonb; vno integer;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 if not private.sponsor_eval_can_manage() then raise exception 'Sponsor Lead, Chairman or admin required'; end if;
 if admin and _id is not null and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Admin override reason required'; end if;
 if length(btrim(coalesce(_title,'')))=0 then raise exception 'Proposal name is required'; end if;
 if exists(select 1 from private.sponsor_proposals p where lower(btrim(p.title))=lower(btrim(_title)) and p.id is distinct from _id) then raise exception 'A proposal with this name already exists. Choose a unique name.'; end if;
 if _id is null then
  insert into private.sponsor_proposals(prospect_id,package_id,template_id,title,content_html,amount_kes,duration,follow_up_date,created_by,updated_by)
  values(_prospect_id,_package_id,_template_id,btrim(_title),_content_html,_amount_kes,coalesce(_duration,''),_follow_up_date,auth.uid(),auth.uid()) returning id into rid;
 else
  select to_jsonb(p) into old_j from private.sponsor_proposals p where id=_id for update;
  if old_j is null then raise exception 'Proposal not found'; end if;
  if old_j->>'status' in ('sent','accepted','declined') and not (admin or 'chairman'=any(r)) then raise exception 'Only Chairman or admin can change a finalized proposal'; end if;
  update private.sponsor_proposals set prospect_id=_prospect_id,package_id=_package_id,template_id=_template_id,title=btrim(_title),content_html=_content_html,amount_kes=_amount_kes,duration=coalesce(_duration,''),follow_up_date=_follow_up_date,updated_by=auth.uid(),updated_at=now(),status=case when status='approved' then 'draft' else status end where id=_id returning id into rid;
 end if;
 select coalesce(max(version_no),0)+1 into vno from private.sponsor_proposal_versions where proposal_id=rid;
 insert into private.sponsor_proposal_versions(proposal_id,version_no,content_html,status,changed_by) values(rid,vno,_content_html,'draft',auth.uid());
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason) values(auth.uid(),'sponsor_proposals',rid,case when admin and _id is not null then 'admin_override' when _id is null then 'proposal_created' else 'proposal_version_saved' end,old_j,jsonb_build_object('title',_title,'content_html',_content_html,'amount_kes',_amount_kes,'status','draft','version_no',vno),_reason);
 return rid;
end $function$
```
