# Production routine evidence — batch 028

- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL baseline: 17.11
- Extraction: read-only catalog query
- Ordinals: 131–135 of 166
- Ordering: schema, routine name, identity arguments, OID
- Captured: full `pg_get_functiondef`, owner, language, routine kind, security-definer, volatility, strictness, parallel safety, configuration, raw ACL, result type.
- Query filter: schemas `public` and `private`.
- No production writes, grants, revokes, or migrations executed.

## 131 — public.sponsor_lead_get_link_options()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_get_link_options()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then
   raise exception 'Sponsor Lead or Platform Admin required' using errcode='42501';
 end if;
 return jsonb_build_object(
  'sponsor_users',coalesce((select jsonb_agg(jsonb_build_object('user_id',u.id,'email',u.email,'linked_sponsor_id',l.sponsor_record_id,'link_id',l.id)
    order by u.email)
    from auth.users u join private.role_assignments r on r.user_id=u.id and r.active and r.role_key='sponsor'
    join private.account_access aa on aa.user_id=u.id and aa.status='approved'
    left join private.sponsor_user_links l on l.user_id=u.id and l.active
    where u.email_confirmed_at is not null),'[]'::jsonb),
  'sponsors',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'name',c.data->>'name','details',c.data->>'details',
    'logo_url',c.data->>'logo_url','contact_person',d.contact_person,'contact_email',d.contact_email,'contact_phone',d.contact_phone)
    order by c.data->>'name') from private.club_records c
    left join private.sponsor_private_details d on d.sponsor_record_id=c.id
    where c.record_type='sponsor' and c.publication_status='approved'),'[]'::jsonb),
  'profile_edits',coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'sponsor_record_id',e.sponsor_record_id,
    'sponsor_name',c.data->>'name','requested_by',e.requested_by,'company_name',e.company_name,
    'contact_person',e.contact_person,'contact_email',e.contact_email,'contact_phone',e.contact_phone,
    'logo_url',e.logo_url,'public_description',e.public_description,'status',e.status,'created_at',e.created_at)
    order by e.created_at desc) from private.sponsor_profile_edits e
    join private.club_records c on c.id=e.sponsor_record_id where e.status in ('draft','submitted')),'[]'::jsonb)
 );
end $function$
```

## 132 — public.sponsor_lead_get_links()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_get_links()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then
   raise exception 'Sponsor Lead or Platform Admin required' using errcode='42501';
 end if;
 return coalesce((select jsonb_agg(jsonb_build_object(
   'id',l.id,'user_id',l.user_id,'sponsor_record_id',l.sponsor_record_id,'active',l.active,
   'linked_at',l.linked_at,'linked_by',l.linked_by,'unlinked_at',l.unlinked_at,'reason',l.reason,
   'email',u.email,'sponsor_name',c.data->>'name'
 ) order by l.active desc,l.linked_at desc)
 from private.sponsor_user_links l
 join auth.users u on u.id=l.user_id
 join private.club_records c on c.id=l.sponsor_record_id), '[]'::jsonb);
end $function$
```

## 133 — public.sponsor_lead_get_portal_notifications()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_get_portal_notifications()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then
   raise exception 'Sponsor Lead or admin required' using errcode='42501';
 end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',n.id,'title',n.title,'body',n.body,'request_id',n.request_id,'created_at',n.created_at)
   order by n.created_at desc) from private.sponsor_portal_notifications n where n.recipient_user_id=auth.uid() and n.read_at is null),'[]'::jsonb);
end $function$
```

## 134 — public.sponsor_lead_get_workspace()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_get_workspace()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; admin boolean; lead boolean; treasurer boolean; media boolean; secretary boolean;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 r:=private.current_club_roles(); admin:=private.is_active_platform_admin(auth.uid());
 lead:=admin or 'chairman'=any(r) or 'sponsor_lead'=any(r);
 treasurer:=admin or 'chairman'=any(r) or 'treasurer'=any(r);
 media:=admin or 'chairman'=any(r) or 'media_team'=any(r);
 secretary:=admin or 'chairman'=any(r) or 'secretary'=any(r);
 if not (lead or treasurer or media or secretary) then raise exception 'Approved club role required'; end if;
 return jsonb_build_object(
  'is_admin',admin,'roles',to_jsonb(r),
  'prospects',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from private.sponsor_prospects x),'[]'::jsonb) else '[]'::jsonb end,
  'packages',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.name) from private.sponsor_packages x),'[]'::jsonb) else '[]'::jsonb end,
  'agreements',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.end_date nulls last) from private.sponsor_agreements x),'[]'::jsonb) when treasurer then coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'sponsor_name',a.sponsor_name,'start_date',a.start_date,'end_date',a.end_date,'amount_kes',a.amount_kes,'payment_schedule',a.payment_schedule,'status',a.status) order by a.end_date nulls last) from private.sponsor_agreements a),'[]'::jsonb) else '[]'::jsonb end,
  'contributions',case when lead or treasurer then coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'sponsor_name',c.sponsor_name,'contribution_kind',c.contribution_kind,'pledged_amount_kes',c.pledged_amount_kes,'in_kind_description',c.in_kind_description,'receipt_status',c.receipt_status,'received_amount_kes',c.received_amount_kes,'treasurer_confirmed_at',c.treasurer_confirmed_at) order by c.created_at desc) from private.sponsor_contributions c),'[]'::jsonb) else '[]'::jsonb end,
  'benefits',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.sponsor_name) from private.sponsor_benefit_delivery x),'[]'::jsonb) else '[]'::jsonb end,
  'communications',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.occurred_on desc) from private.sponsor_communications x),'[]'::jsonb) else '[]'::jsonb end,
  'requests',case when lead then coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from private.sponsor_role_requests x),'[]'::jsonb) else coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from private.sponsor_role_requests x where (media and target_role='media_team') or (secretary and target_role='secretary')),'[]'::jsonb) end,
  'audit',case when admin then coalesce((select jsonb_agg(to_jsonb(a) order by a.created_at desc) from private.sponsor_workspace_audit a),'[]'::jsonb) else '[]'::jsonb end
 );
end $function$
```

## 135 — public.sponsor_lead_review_profile_edit(_edit_id uuid, _decision text, _reason text)

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`; SECURITY DEFINER `true`; volatility `v`; strict `false`; parallel `u`; config `search_path=""`.
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.sponsor_lead_review_profile_edit(_edit_id uuid, _decision text, _reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_edit private.sponsor_profile_edits%rowtype; v_admin boolean; v_record private.club_records%rowtype; v_old jsonb; v_private_old jsonb;
begin
 if auth.uid() is null or not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles())) then raise exception 'Sponsor Lead or Platform Admin required' using errcode='42501'; end if;
 if _decision not in ('approved','declined') then raise exception 'Invalid decision'; end if;
 if length(btrim(coalesce(_reason,'')))<3 then raise exception 'Review reason required'; end if;
 select * into v_edit from private.sponsor_profile_edits where id=_edit_id for update;
 if not found then raise exception 'Profile draft not found'; end if;
 if v_edit.status not in ('draft','submitted') then raise exception 'Only pending sponsor detail drafts can be reviewed'; end if;
 select * into v_record from private.club_records where id=v_edit.sponsor_record_id for update;
 v_old:=to_jsonb(v_record);
 select to_jsonb(d) into v_private_old from private.sponsor_private_details d where d.sponsor_record_id=v_edit.sponsor_record_id for update;
 if _decision='approved' then
   -- Only public-facing fields go into club_records; contact details stay in a private table.
   update private.club_records set data=data || jsonb_build_object('name',v_edit.company_name,'logo_url',v_edit.logo_url,'details',v_edit.public_description),updated_by=auth.uid(),updated_at=now(),publication_status='approved',approved_by=auth.uid(),approved_at=now()
   where id=v_edit.sponsor_record_id;
   insert into private.sponsor_private_details(sponsor_record_id,contact_person,contact_email,contact_phone,updated_by)
   values(v_edit.sponsor_record_id,v_edit.contact_person,v_edit.contact_email,v_edit.contact_phone,auth.uid())
   on conflict(sponsor_record_id) do update set contact_person=excluded.contact_person,contact_email=excluded.contact_email,contact_phone=excluded.contact_phone,updated_by=auth.uid(),updated_at=now();
 end if;
 update private.sponsor_profile_edits set status=_decision,reviewed_by=auth.uid(),reviewed_at=now(),review_note=btrim(_reason),updated_at=now() where id=_edit_id;
 insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
 values(auth.uid(),'sponsor_profile_edits',_edit_id,case when private.is_active_platform_admin(auth.uid()) then 'admin_override_profile_edit_'||_decision else 'profile_edit_'||_decision end,
   jsonb_build_object('public_record',v_old,'private_contact_details',v_private_old),
   jsonb_build_object('edit_id',_edit_id,'decision',_decision,'sponsor_record_id',v_edit.sponsor_record_id,
     'approved_public_fields',jsonb_build_object('name',v_edit.company_name,'logo_url',v_edit.logo_url,'details',v_edit.public_description),
     'private_contact_details',jsonb_build_object('contact_person',v_edit.contact_person,'contact_email',v_edit.contact_email,'contact_phone',v_edit.contact_phone)),
   btrim(_reason));
 return jsonb_build_object('ok',true,'status',_decision);
end $function$
```
