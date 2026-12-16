# Production routine evidence — batch 034

- Capture date: 2026-12-17
- Production PostgreSQL: 17.11
- Source: read-only catalog query against project `owvvimydkjsjlrmnzvdi`
- Scope: `public` and `private` routines, global ordinal range 161–165
- Ordering: `row_number() OVER (ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid), p.oid)`
- Result: 5 rows returned; ordinals 161 through 165 contiguous.
- Query mode: SELECT only. No production writes, grants, revokes, or candidate migrations.

## Captured metadata and definitions

### Ordinal 161 — public.treasurer_public_published_reports()

- Result: `jsonb`; owner `postgres`; language `sql`; kind `f`
- SECURITY DEFINER: `true`; volatility `s` (STABLE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_public_published_reports()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(jsonb_build_object(
  'title',f.title,'record_date',f.record_date,'category',f.category,'published_at',f.published_at,
  'summary',jsonb_strip_nulls(jsonb_build_object(
   'start_date',f.payload->'start_date','end_date',f.payload->'end_date','currency',f.payload->'currency',
   'income_kes',f.payload->'income_kes','expenses_kes',f.payload->'expenses_kes',
   'period_net_kes',f.payload->'period_net_kes','balance_kes',f.payload->'balance_kes'
  ))
 ) order by f.record_date desc),'[]'::jsonb)
 from private.treasurer_records f where f.record_type='financial_report' and f.status='published' and f.published_at is not null
$function$
```

### Ordinal 162 — public.treasurer_receipt_access(_owner text, _upload boolean)

- Result: `boolean`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `s` (STABLE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_receipt_access(_owner text, _upload boolean DEFAULT false)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; uid uuid; adm boolean;
begin
 uid:=auth.uid(); if uid is null then return false; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(uid);
 if _upload then return _owner=uid::text and (adm or r && array['chairman','treasurer','team_manager','coach','secretary','vice_chairman','player_welfare','sponsor_lead']::text[]); end if;
 return _owner=uid::text or adm or r && array['chairman','treasurer','secretary']::text[];
end $function$
```

### Ordinal 163 — public.treasurer_review_record(_id uuid, _decision text, _reason text)

- Result: `boolean`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_review_record(_id uuid, _decision text, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; treas boolean; chair boolean; old private.treasurer_records%rowtype; ledger_type text; amount numeric;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid()); treas:=coalesce('treasurer'=any(r),false); chair:=coalesce('chairman'=any(r),false);
 if not(adm or treas or chair) then raise exception 'Treasurer, Chairman or Platform Admin required'; end if;
 if _decision not in('approved','rejected','queried','published') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Decision and reason (minimum 3 characters) required'; end if;
 select * into old from private.treasurer_records where id=_id for update;
 if not found then raise exception 'Record not found'; end if;
 if old.record_type='requisition' and not(adm or treas or chair) then raise exception 'Cannot review requisition'; end if;
 if old.status='approved' then raise exception 'Approved finance records are immutable; create a separately reviewed adjustment or reversal'; end if;
 if _decision='published' then
  if old.record_type<>'financial_report' then raise exception 'Only financial reports may be published'; end if;
  if old.status<>'approved' then raise exception 'A financial report must be approved before publication'; end if;
  if not(adm or chair) then raise exception 'Chairman or Platform Admin must explicitly publish approved reports'; end if;
 end if;
 if old.status='pending' and old.submitted_by=auth.uid() then raise exception 'Cannot approve your own requisition'; end if;
 update private.treasurer_records set status=_decision,reviewed_by=auth.uid(),reviewed_at=now(),review_reason=btrim(_reason),published_at=case when _decision='published' then now() else null end,updated_by=auth.uid(),updated_at=now() where id=_id;
 if _decision='approved' and old.status<>'approved' then
  if old.record_type='income' then ledger_type:='income'; amount:=old.amount_kes;
  elsif old.record_type='sponsor_fund' and lower(coalesce(old.category,''))='received' then ledger_type:='income'; amount:=old.amount_kes;
  elsif old.record_type='member_contribution' and lower(coalesce(old.category,'')) in('paid','received') then ledger_type:='income'; amount:=old.amount_kes;
  elsif old.record_type='expense' or old.record_type='transport_approval' then ledger_type:='expense'; amount:=-old.amount_kes;
  end if;
  if ledger_type is not null and amount<>0 then
   insert into private.club_financial_ledger(entry_type,amount_kes,description,source_treasurer_record_id,actor_user_id,approved_by,transaction_date) values(ledger_type,amount,old.title,_id,old.created_by,auth.uid(),coalesce(old.record_date,current_date));
  end if;
 end if;
 insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,old_data,new_data,reason,is_admin_override)
 values(auth.uid(),_id,case when adm or chair then 'chairman_admin_override_'||_decision else 'treasurer_'||_decision end,
 jsonb_build_object('status',old.status,'title',old.title,'amount_kes',old.amount_kes::text),
 jsonb_build_object('status',_decision,'title',old.title,'amount_kes',old.amount_kes::text),btrim(_reason),adm or chair);
 return true;
end $function$
```

### Ordinal 164 — public.treasurer_review_tm_transport(_id uuid, _decision text, _reason text, _approved_amount_kes numeric)

- Result: `uuid`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_review_tm_transport(_id uuid, _decision text, _reason text, _approved_amount_kes numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; treas boolean; chair boolean; old private.tm_records%rowtype; rid uuid; amt numeric; payload jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles();adm:=private.is_active_platform_admin(auth.uid());treas:=coalesce('treasurer'=any(r),false);chair:=coalesce('chairman'=any(r),false);
 if not(adm or treas or chair) then raise exception 'Treasurer, Chairman or Platform Admin required'; end if;
 if _decision not in('approved','rejected','queried') or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Decision and reason required'; end if;
 select * into old from private.tm_records where id=_id and section_key='transport_logistics' for update;
 if not found then raise exception 'Team Manager transport plan not found'; end if;
 if old.created_by=auth.uid() then raise exception 'Cannot approve your own transport plan'; end if;
 if old.publication_status='approved' then raise exception 'Transport plan is already approved; submit an adjustment instead'; end if;
 if _decision='approved' then
  if _approved_amount_kes is null or _approved_amount_kes<=0 or _approved_amount_kes>100000000000 then raise exception 'Enter the explicitly approved total fare in KES'; end if;
  amt:=_approved_amount_kes;
  payload:=jsonb_build_object('source_tm_record_id',old.id,'trip_plan',old.data,'approval_reason',btrim(_reason));
  insert into private.treasurer_records(record_type,title,amount_kes,record_date,category,source,receipt_reference,payload,status,created_by,updated_by,submitted_by,reviewed_by,reviewed_at,review_reason)
  values('expense','Approved TM transport: '||coalesce(old.data->>'fixture','trip'),amt,current_date,'transport','Team Manager transport plan',old.id::text,payload,'approved',old.created_by,auth.uid(),old.created_by,auth.uid(),now(),btrim(_reason)) returning id into rid;
  insert into private.club_financial_ledger(entry_type,amount_kes,description,source_treasurer_record_id,actor_user_id,approved_by)
  values('expense',-amt,'Approved Team Manager transport: '||coalesce(old.data->>'fixture','trip'),rid,old.created_by,auth.uid());
  update private.tm_records set publication_status='approved',approved_by=auth.uid(),approved_at=now(),updated_by=auth.uid(),updated_at=now() where id=old.id;
 else
  rid:=old.id;
  update private.tm_records set treasurer_status=_decision,treasurer_reviewed_by=auth.uid(),treasurer_reviewed_at=now(),treasurer_review_reason=btrim(_reason),updated_by=auth.uid(),updated_at=now() where id=old.id;
 end if;
 if _decision='approved' then update private.tm_records set treasurer_status='approved',treasurer_reviewed_by=auth.uid(),treasurer_reviewed_at=now(),treasurer_review_reason=btrim(_reason) where id=old.id; end if;
 insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(auth.uid(),old.id,'transport_logistics','treasurer_transport_'||_decision,old.data,
 case when _decision='approved' then jsonb_build_object('approved_amount_kes',_approved_amount_kes::text,'expense_record_id',rid) else old.data end,
 old.publication_status,case when _decision='approved' then 'approved' else old.publication_status end,adm or chair,btrim(_reason));
 insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,old_data,new_data,reason,is_admin_override)
 values(auth.uid(),rid,'tm_transport_'||_decision,jsonb_build_object('tm_record_id',old.id,'trip_plan',old.data),jsonb_build_object('approved_amount_kes',_approved_amount_kes::text,'decision',_decision),btrim(_reason),adm or chair);
 return rid;
end $function$
```

### Ordinal 165 — public.treasurer_save_record(_id uuid, _record_type text, _title text, _amount_kes numeric, _record_date date, _category text, _source text, _receipt_reference text, _payload jsonb, _sponsor_user_id uuid, _reason text)

- Result: `uuid`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_save_record(_id uuid, _record_type text, _title text, _amount_kes numeric, _record_date date, _category text, _source text, _receipt_reference text, _payload jsonb DEFAULT '{}'::jsonb, _sponsor_user_id uuid DEFAULT NULL::uuid, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; treas boolean; chair boolean; old private.treasurer_records%rowtype; rid uuid; oldj jsonb; newj jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles(); adm:=private.is_active_platform_admin(auth.uid()); treas:=coalesce('treasurer'=any(r),false); chair:=coalesce('chairman'=any(r),false);
 if _id is null and not treas then raise exception 'Only the Treasurer may create finance records'; end if;
 if _id is not null and not treas then raise exception 'Only the Treasurer may edit finance records; Chairman/Admin may override decisions only'; end if;
 if _record_type not in('income','expense','transport_approval','budget','sponsor_fund','member_contribution','receipt','financial_report') then raise exception 'Unsupported Treasurer record type'; end if;
 if length(btrim(coalesce(_title,'')))<2 or _amount_kes is null or _amount_kes<0 or _amount_kes>100000000000 or coalesce(jsonb_typeof(_payload),'object')<>'object' then raise exception 'Valid title, non-negative KES amount and object details are required'; end if;
 newj:=jsonb_build_object('record_type',_record_type,'title',btrim(_title),'amount_kes',_amount_kes::text,'record_date',_record_date,'category',_category,'source',_source,'receipt_reference',_receipt_reference,'payload',coalesce(_payload,'{}'::jsonb),'sponsor_user_id',_sponsor_user_id);
 if _id is null then
  insert into private.treasurer_records(record_type,title,amount_kes,record_date,category,source,receipt_reference,payload,status,created_by,updated_by,sponsor_user_id)
  values(_record_type,btrim(_title),_amount_kes,_record_date,nullif(_category,''),nullif(_source,''),nullif(_receipt_reference,''),coalesce(_payload,'{}'::jsonb),'draft',auth.uid(),auth.uid(),_sponsor_user_id) returning id into rid;
  insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,new_data) values(auth.uid(),rid,'finance_record_created_as_draft',newj);
 else
  select * into old from private.treasurer_records where id=_id for update;
  if not found then raise exception 'Finance record not found'; end if;
  if old.status='approved' then raise exception 'Approved finance records are immutable; create a separately reviewed adjustment or reversal'; end if;
  
  oldj:=jsonb_build_object('record_type',old.record_type,'title',old.title,'amount_kes',old.amount_kes::text,'record_date',old.record_date,'category',old.category,'source',old.source,'receipt_reference',old.receipt_reference,'payload',old.payload,'status',old.status,'sponsor_user_id',old.sponsor_user_id);
  update private.treasurer_records set record_type=_record_type,title=btrim(_title),amount_kes=_amount_kes,record_date=_record_date,category=nullif(_category,''),source=nullif(_source,''),receipt_reference=nullif(_receipt_reference,''),payload=coalesce(_payload,'{}'::jsonb),sponsor_user_id=_sponsor_user_id,status='draft',updated_by=auth.uid(),updated_at=now(),reviewed_by=null,reviewed_at=null,review_reason=null,published_at=null where id=_id returning id into rid;
  insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,old_data,new_data,reason,is_admin_override)
  values(auth.uid(),rid,'finance_record_edited_as_draft',oldj,newj,nullif(btrim(_reason),''),false);
 end if;
 return rid;
end $function$
```

## Completeness note

This is one bounded five-routine page. Ordinals are page coordinates from the stated ordering, not immutable identifiers; reconcile exact routine identities against the protected PostgreSQL 17.11 schema-only export when available. This batch does not establish completeness of the full routine inventory or ACL reconciliation.
