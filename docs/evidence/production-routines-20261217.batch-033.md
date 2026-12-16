# Production routine evidence — batch 033

- Capture date: 2026-12-17
- Production PostgreSQL: 17.11
- Source: read-only catalog query against project `owvvimydkjsjlrmnzvdi`
- Scope: `public` and `private` routines, global ordinal range 156–160
- Ordering: `row_number() OVER (ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid), p.oid)`
- Result: 5 rows returned; ordinals 156 through 160 contiguous.
- Query mode: SELECT only. No production writes, grants, revokes, or candidate migrations.

## Captured metadata and definitions

### Ordinal 156 — public.tm_submit_expense(_expense_id uuid, _data jsonb, _reason text)

- Result: `uuid`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_submit_expense(_expense_id uuid, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r text[];
  adm boolean;
  tm boolean;
  oldrow private.club_financial_expenses%rowtype;
  id2 uuid;
  cat text;
  descr text;
  amt numeric;
  d date;
  squad text;
  oldj jsonb;
  newj jsonb;
begin
  if auth.uid() is null then raise exception 'Sign-in required'; end if;
  adm:=private.is_active_platform_admin(auth.uid());
  r:=private.current_club_roles();
  tm:='team_manager'=any(r);
  if not (adm or r && array['chairman','secretary','treasurer']::text[]) then
    raise exception 'Only Chairman, Secretary, Treasurer, or Platform Admin may access club expenses';
  end if;
  if _data is null or jsonb_typeof(_data)<>'object'
     or exists(select 1 from jsonb_object_keys(_data) k
               where k not in('category','description','amount_kes','expense_date','squad_number')) then
    raise exception 'Invalid expense fields';
  end if;
  cat:=_data->>'category';
  descr:=btrim(coalesce(_data->>'description',''));
  squad:=btrim(coalesce(_data->>'squad_number',''));
  begin
    amt:=(_data->>'amount_kes')::numeric;
    d:=(_data->>'expense_date')::date;
  exception when others then
    raise exception 'Enter a valid amount and expense date';
  end;
  if cat is null or cat not in('transport','refreshments','kit_equipment','medical_first_aid','venue_pitch','other')
     or length(descr)<3 or length(descr)>3000 or amt is null or amt<=0 or amt>100000000
     or d is null or length(squad)>80 then
    raise exception 'Expense category, purpose, positive KES amount and date are required; squad number must be 80 characters or fewer';
  end if;
  newj:=jsonb_build_object('category',cat,'description',descr,'amount_kes',amt::text,'expense_date',d::text,'squad_number',squad);
  if _expense_id is null then
    insert into private.club_financial_expenses(category,description,amount_kes,expense_date,squad_number,created_by,updated_by)
    values(cat,descr,amt,d,squad,auth.uid(),auth.uid()) returning id into id2;
    insert into private.club_financial_audit(actor_user_id,expense_id,action_key,new_data,new_status)
    values(auth.uid(),id2,'expense_submitted',newj,'pending');
  else
    select * into oldrow from private.club_financial_expenses where id=_expense_id for update;
    if not found then raise exception 'Expense not found'; end if;
    if not adm and not 'chairman'=any(r) and oldrow.created_by<>auth.uid() then
      raise exception 'You can edit only expenses you submitted';
    end if;
    if oldrow.status='approved' and not(adm or 'chairman'=any(r)) then
      raise exception 'Approved expenses are locked for financial integrity';
    end if;
    if oldrow.status='approved' then
      insert into private.club_financial_ledger(entry_type,amount_kes,description,source_expense_id,actor_user_id,approved_by)
      values('expense_reversal',abs(oldrow.amount_kes),'Admin correction reversal: '||oldrow.description,oldrow.id,auth.uid(),auth.uid());
    end if;
    oldj:=jsonb_build_object('category',oldrow.category,'description',oldrow.description,
      'amount_kes',oldrow.amount_kes::text,'expense_date',oldrow.expense_date::text,'squad_number',oldrow.squad_number);
    update private.club_financial_expenses set category=cat,description=descr,amount_kes=amt,expense_date=d,squad_number=squad,
      status='pending',reviewed_by=null,reviewed_at=null,review_reason=null,approved_ledger_entry_id=null,
      updated_by=auth.uid(),updated_at=now() where id=_expense_id;
    id2:=_expense_id;
    insert into private.club_financial_audit(actor_user_id,expense_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
    values(auth.uid(),id2,
      case when adm or 'chairman'=any(r) and not tm then 'admin_override_expense_updated' else 'expense_updated' end,
      oldj,newj,oldrow.status,'pending',adm or ('chairman'=any(r) and not tm),
      case when adm or 'chairman'=any(r) and not tm then coalesce(nullif(btrim(_reason),''),'Administrator correction')
           else 'Updated; Treasurer approval required again' end);
  end if;
  return id2;
end
$function$
```

### Ordinal 157 — public.treasurer_confirm_opening_balance(_amount_kes numeric, _note text, _confirm_as text, _reason text)

- Result: `boolean`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_confirm_opening_balance(_amount_kes numeric, _note text, _confirm_as text, _reason text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; old private.treasurer_opening_balance%rowtype;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles();adm:=private.is_active_platform_admin(auth.uid());
 if _amount_kes is null or _amount_kes<0 or _amount_kes>100000000000 or length(btrim(coalesce(_note,'')))<3 then raise exception 'Valid opening balance and explanation required'; end if;
 select * into old from private.treasurer_opening_balance where id=true for update;
 if found and old.locked_at is not null and not adm then raise exception 'Opening balance is locked; Platform Admin override required'; end if;
 if found and old.locked_at is not null and adm and length(btrim(coalesce(_reason,'')))<3 then raise exception 'Platform Admin override reason required'; end if;
 if _confirm_as='treasurer' and ('treasurer'=any(r) or adm) then
  if found and old.chairman_confirmed_by=auth.uid() then raise exception 'Opening balance requires separate Treasurer and Chairman accounts'; end if;
  insert into private.treasurer_opening_balance(id,amount_kes,note,treasurer_confirmed_by,treasurer_confirmed_at,chairman_confirmed_by,chairman_confirmed_at,locked_at,updated_by)
  values(true,_amount_kes,btrim(_note),auth.uid(),now(),null,null,null,auth.uid())
  on conflict(id) do update set amount_kes=excluded.amount_kes,note=excluded.note,treasurer_confirmed_by=auth.uid(),treasurer_confirmed_at=now(),chairman_confirmed_by=null,chairman_confirmed_at=null,locked_at=null,updated_by=auth.uid(),updated_at=now();
 elsif _confirm_as='chairman' and ('chairman'=any(r) or adm) then
  if not found then raise exception 'Treasurer must record and confirm the opening balance first'; end if;
  if old.treasurer_confirmed_by=auth.uid() then raise exception 'Opening balance requires separate Treasurer and Chairman accounts'; end if;
  if old.amount_kes<>_amount_kes then raise exception 'Chairman confirmation amount must match the Treasurer-confirmed amount'; end if;
  update private.treasurer_opening_balance set chairman_confirmed_by=auth.uid(),chairman_confirmed_at=now(),updated_by=auth.uid(),updated_at=now() where id=true;
 else raise exception 'Matching Treasurer or Chairman role required'; end if;
 if found and old.locked_at is not null and adm and _amount_kes<>old.amount_kes then
  insert into private.club_financial_ledger(entry_type,amount_kes,description,actor_user_id,approved_by) values('adjustment',_amount_kes-old.amount_kes,'Platform Admin opening-balance override: '||btrim(_reason),auth.uid(),auth.uid());
 end if;
 update private.treasurer_opening_balance set locked_at=coalesce(locked_at,now()) where id=true and treasurer_confirmed_at is not null and chairman_confirmed_at is not null;
 insert into private.club_financial_audit(actor_user_id,action_key,old_data,new_data,reason,is_admin_override)
 values(auth.uid(),'opening_balance_'||_confirm_as||'_confirmation',case when found then jsonb_build_object('amount_kes',old.amount_kes::text,'locked_at',old.locked_at) else '{}'::jsonb end,
 jsonb_build_object('amount_kes',_amount_kes::text,'confirm_as',_confirm_as),nullif(btrim(_reason),''),adm and old.locked_at is not null);
 if _amount_kes<>0 and exists(select 1 from private.treasurer_opening_balance where id=true and locked_at is not null) and not exists(select 1 from private.club_financial_ledger where entry_type='opening_balance') then
  insert into private.club_financial_ledger(entry_type,amount_kes,description,actor_user_id,approved_by) values('opening_balance',_amount_kes,'Jointly confirmed opening balance',auth.uid(),auth.uid());
 end if;
 return true;
end $function$
```

### Ordinal 158 — public.treasurer_create_adjustment(_record_id uuid, _amount_kes numeric, _reason text)

- Result: `uuid`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `v` (VOLATILE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_create_adjustment(_record_id uuid, _amount_kes numeric, _reason text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; chair boolean; treas boolean; old private.treasurer_records%rowtype; led uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 r:=private.current_club_roles();adm:=private.is_active_platform_admin(auth.uid());treas:=coalesce('treasurer'=any(r),false);chair:=coalesce('chairman'=any(r),false);
 if not(adm or chair or treas) then raise exception 'Treasurer, Chairman or Platform Admin required'; end if;
 if _amount_kes is null or _amount_kes=0 or abs(_amount_kes)>100000000000 or length(btrim(coalesce(_reason,'')))<3 then raise exception 'Non-zero adjustment amount and reason are required'; end if;
 select * into old from private.treasurer_records where id=_record_id for update;
 if not found then raise exception 'Finance record not found'; end if;
 if old.status<>'approved' then raise exception 'Adjustments are only for approved records'; end if;
 insert into private.club_financial_ledger(entry_type,amount_kes,description,source_treasurer_record_id,actor_user_id,approved_by,transaction_date)
 values('adjustment',_amount_kes,'Adjustment for '||old.title||': '||btrim(_reason),old.id,auth.uid(),auth.uid(),current_date) returning id into led;
 insert into private.club_financial_audit(actor_user_id,treasurer_record_id,action_key,old_data,new_data,reason,is_admin_override)
 values(auth.uid(),old.id,'approved_record_adjustment',jsonb_build_object('title',old.title,'amount_kes',old.amount_kes::text,'status',old.status),
 jsonb_build_object('adjustment_amount_kes',_amount_kes::text,'ledger_entry_id',led,'status_unchanged',true),btrim(_reason),adm or chair);
 return led;
end $function$
```

### Ordinal 159 — public.treasurer_get_dashboard()

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `s` (STABLE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_get_dashboard()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; chair boolean; treas boolean; uid uuid;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 uid:=auth.uid(); adm:=private.is_active_platform_admin(uid); r:=private.current_club_roles();
 chair:=coalesce('chairman'=any(r),false); treas:=coalesce('treasurer'=any(r),false);
 if not (adm or chair or treas or 'secretary'=any(r) or 'vice_chairman'=any(r) or 'sponsor'=any(r) or 'sponsor_lead'=any(r) or 'team_manager'=any(r) or 'coach'=any(r) or 'player'=any(r) or 'player_welfare'=any(r)) then raise exception 'Active club role required'; end if;
 return jsonb_build_object(
  'roles',to_jsonb(coalesce(r,array[]::text[])),'is_admin',adm,'can_manage',treas,'can_override',adm or chair,
  'transport_plans',case when adm or chair or treas then coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'data',t.data,'created_by',t.created_by,'created_at',t.created_at,'treasurer_status',t.treasurer_status,'treasurer_review_reason',t.treasurer_review_reason) order by t.created_at desc) from private.tm_records t where t.section_key='transport_logistics' and t.treasurer_status in('pending','queried','rejected')),'[]'::jsonb) else '[]'::jsonb end,
  'records',coalesce((select jsonb_agg(jsonb_build_object(
    'id',f.id,'record_type',f.record_type,'title',f.title,'amount_kes',f.amount_kes::text,'record_date',f.record_date,'category',f.category,'source',f.source,'receipt_reference',f.receipt_reference,
    'payload',f.payload,'status',f.status,'created_by',f.created_by,'submitted_by',f.submitted_by,'sponsor_user_id',f.sponsor_user_id,'reviewed_by',f.reviewed_by,'reviewed_at',f.reviewed_at,
    'review_reason',f.review_reason,'created_at',f.created_at,'published_at',f.published_at)
    order by f.created_at desc) from private.treasurer_records f
    where (adm or chair or treas or ('sponsor'=any(r) and f.sponsor_user_id=uid)
      or (r && array['secretary','vice_chairman']::text[] and f.record_type='financial_report' and f.status in('approved','published'))
      or (f.record_type='requisition' and f.submitted_by=uid))), '[]'::jsonb),
  'opening_balance',case when adm or chair or treas then (select to_jsonb(o) from private.treasurer_opening_balance o where o.id=true) else null end,
  'ledger',case when adm or chair or treas then coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'entry_type',l.entry_type,'amount_kes',l.amount_kes::text,'description',l.description,'record_id',coalesce(l.source_treasurer_record_id,l.source_expense_id),'created_at',l.created_at) order by l.created_at desc) from (select * from private.club_financial_ledger order by created_at desc limit 100) l),'[]'::jsonb) else '[]'::jsonb end,
  'audit',case when adm or chair or treas then coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'record_id',a.treasurer_record_id,'actor_user_id',a.actor_user_id,'action_key',a.action_key,'old_data',a.old_data,'new_data',a.new_data,'reason',a.reason,'is_admin_override',a.is_admin_override,'created_at',a.created_at) order by a.created_at desc) from (select * from private.club_financial_audit order by created_at desc limit 100) a),'[]'::jsonb) else '[]'::jsonb end
 );
end $function$
```

### Ordinal 160 — public.treasurer_get_period_summary(_start_date date, _end_date date)

- Result: `jsonb`; owner `postgres`; language `plpgsql`; kind `f`
- SECURITY DEFINER: `true`; volatility `s` (STABLE); strict `false`; parallel `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.treasurer_get_period_summary(_start_date date, _end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid());r:=private.current_club_roles();
 if not(adm or coalesce(r,array[]::text[]) && array['chairman','treasurer','secretary','vice_chairman']::text[]) then raise exception 'Finance report access required'; end if;
 if _start_date is null or _end_date is null or _start_date>_end_date then raise exception 'Valid report start and end dates are required'; end if;
 return jsonb_build_object(
  'start_date',_start_date,'end_date',_end_date,'currency','KES',
  'income_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where transaction_date between _start_date and _end_date and entry_type='income'),0),
  'expenses_kes',coalesce(-(select sum(amount_kes) from private.club_financial_ledger where transaction_date between _start_date and _end_date and entry_type='expense'),0)-coalesce((select sum(amount_kes) from private.club_financial_ledger where transaction_date between _start_date and _end_date and entry_type='expense_reversal'),0),
  'period_net_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where transaction_date between _start_date and _end_date),0),
  'balance_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where transaction_date<=_end_date),0)
 );
end $function$
```

## Completeness note

This is one bounded five-routine page. Ordinals are page coordinates from the stated ordering, not immutable identifiers; reconcile exact routine identities against the protected PostgreSQL 17.11 schema-only export when available. This batch does not establish completeness of the full routine inventory or ACL reconciliation.
