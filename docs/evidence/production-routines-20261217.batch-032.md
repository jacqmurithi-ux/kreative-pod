# Production routine evidence — batch 032

- Capture date: 2026-12-17
- Production PostgreSQL: 17.11
- Source: read-only catalog query against project `owvvimydkjsjlrmnzvdi`
- Scope: `public` and `private` routines, global ordinal range 151–155
- Ordering: `row_number() OVER (ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid), p.oid)`
- Result: 5 rows returned; ordinals 151 through 155 contiguous.
- Query mode: SELECT only. No production writes, grants, revokes, or candidate migrations.

## Captured metadata and definitions

The following definitions are the exact `pg_get_functiondef` text returned by the catalog query. Metadata is recorded alongside each definition.

### Ordinal 151 — public.tm_get_audit(_record_id uuid)

- Result: `jsonb`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `s` (STABLE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_get_audit(_record_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid());r:=private.current_club_roles();
 if not(adm or 'chairman'=any(r) or 'team_manager'=any(r) or 'player_welfare'=any(r)) then raise exception 'Not authorized to view TM audit'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'actor_user_id',a.actor_user_id,'record_id',a.record_id,'section_key',a.section_key,'action_key',a.action_key,'old_data',a.old_data,'new_data',a.new_data,'old_status',a.old_status,'new_status',a.new_status,'is_admin_override',a.is_admin_override,'reason',a.reason,'created_at',a.created_at) order by a.created_at desc)
 from private.tm_record_audit a where (_record_id is null or a.record_id=_record_id)
 and (adm or 'chairman'=any(r) or 'team_manager'=any(r) or ('player_welfare'=any(r) and a.section_key='discipline_welfare'))),'[]'::jsonb);
end $function$
```

### Ordinal 152 — public.tm_get_expenses()

- Result: `jsonb`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `s` (STABLE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_get_expenses()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if not (adm or r && array['chairman','treasurer']::text[]) then
  raise exception 'Expense record access is restricted to Chairman, Treasurer, or Platform Admin' using errcode='42501';
 end if;
 return coalesce((select jsonb_agg(jsonb_build_object(
   'id',e.id,'record_type','tm_expenses','data',jsonb_build_object('category',e.category,'description',e.description,
   'amount_kes',e.amount_kes::text,'expense_date',e.expense_date::text,'squad_number',e.squad_number),
   'status',e.status,'publication_status',e.status,'created_by',e.created_by,'updated_by',e.updated_by,
   'reviewed_by',e.reviewed_by,'reviewed_at',e.reviewed_at,'review_reason',e.review_reason,
   'created_at',e.created_at,'updated_at',e.updated_at,'can_review',adm or 'chairman'=any(r) or 'treasurer'=any(r))
   order by e.created_at desc) from private.club_financial_expenses e),'[]'::jsonb);
end $function$
```

### Ordinal 153 — public.tm_review_expense(_expense_id uuid, _decision text, _reason text)

- Result: `boolean`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `v` (VOLATILE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_review_expense(_expense_id uuid, _decision text, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 r text[];
 oldrow private.club_financial_expenses%rowtype;
 led uuid;
 action_name text;
begin
 if auth.uid() is null then
  raise exception 'Sign-in required';
 end if;

 -- Platform Admin must not approve club expenses, even if that identity also
 -- carries a club role. This guard intentionally precedes the role allow-list.
 if private.is_active_platform_admin(auth.uid()) then
  raise exception 'Platform Admin cannot approve or reject club expenses';
 end if;

 r:=private.current_club_roles();
 if not (r && array['chairman','secretary','treasurer']::text[]) then
  raise exception 'Chairperson, Secretary, or Treasurer approval required';
 end if;

 if _decision is null or _decision not in ('approved','rejected')
    or _reason is null or length(btrim(_reason))<3 or length(_reason)>1000 then
  raise exception 'Valid decision and review reason required';
 end if;

 select * into oldrow
 from private.club_financial_expenses
 where id=_expense_id
 for update;

 if not found then
  raise exception 'Expense not found';
 end if;
 if oldrow.created_by=auth.uid() then
  raise exception 'You cannot approve or reject your own expense';
 end if;
 if oldrow.status<>'pending' then
  raise exception 'Only pending expenses can be reviewed';
 end if;

 if _decision='approved' then
  insert into private.club_financial_ledger(
   entry_type,amount_kes,description,source_expense_id,actor_user_id,approved_by,transaction_date
  )
  values(
   'expense',-oldrow.amount_kes,oldrow.category||': '||oldrow.description,
   oldrow.id,auth.uid(),auth.uid(),oldrow.expense_date
  )
  returning id into led;

  update private.club_financial_expenses
  set status='approved',reviewed_by=auth.uid(),reviewed_at=now(),
      review_reason=btrim(_reason),approved_ledger_entry_id=led,
      updated_by=auth.uid(),updated_at=now()
  where id=_expense_id;
 else
  update private.club_financial_expenses
  set status='rejected',reviewed_by=auth.uid(),reviewed_at=now(),
      review_reason=btrim(_reason),updated_by=auth.uid(),updated_at=now()
  where id=_expense_id;
 end if;

 action_name:=case
  when 'chairman'=any(r) then 'chairperson_'||_decision
  when 'secretary'=any(r) then 'secretary_'||_decision
  else 'treasurer_'||_decision
 end;

 insert into private.club_financial_audit(
  actor_user_id,expense_id,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason
 )
 values(
  auth.uid(),_expense_id,action_name,
  jsonb_build_object(
   'category',oldrow.category,'description',oldrow.description,
   'amount_kes',oldrow.amount_kes::text,'expense_date',oldrow.expense_date::text,
   'status',oldrow.status
  ),
  jsonb_build_object(
   'category',oldrow.category,'description',oldrow.description,
   'amount_kes',oldrow.amount_kes::text,'expense_date',oldrow.expense_date::text,
   'status',_decision,'reviewed_by',auth.uid(),'review_reason',btrim(_reason),
   'approved_ledger_entry_id',led
  ),
  oldrow.status,_decision,false,btrim(_reason)
 );

 return true;
end
$function$
```

### Ordinal 154 — public.tm_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)

- Result: `uuid`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `v` (VOLATILE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; oldrow private.tm_records%rowtype; id2 uuid; over boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid());r:=private.current_club_roles();
 if not(adm or 'chairman'=any(r) or 'team_manager'=any(r)) then raise exception 'Only TM or administrator can edit TM records'; end if;
 if not private.valid_tm_record_data(_section_key,_data) then raise exception 'Invalid TM section or field values'; end if;
 if _record_id is not null then
  select * into oldrow from private.tm_records where id=_record_id for update;
  if not found then raise exception 'TM record not found'; end if;
  over:=adm or 'chairman'=any(r);
  if over and not('team_manager'=any(r)) and (_reason is null or length(btrim(_reason))<3) then raise exception 'Administrator override reason of at least 3 characters required'; end if;
  update private.tm_records set section_key=_section_key,data=_data,publication_status='draft',approved_by=null,approved_at=null,updated_by=auth.uid(),updated_at=now() where id=_record_id returning id into id2;
  insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
  values(auth.uid(),id2,_section_key,case when over and not('team_manager'=any(r)) then 'admin_override_updated' else 'record_updated' end,oldrow.data,_data,oldrow.publication_status,'draft',over,case when over then coalesce(nullif(btrim(_reason),''),'Administrator override') else 'Saved as draft; approval reset' end);
 else
  insert into private.tm_records(section_key,data,created_by,updated_by) values(_section_key,_data,auth.uid(),auth.uid()) returning id into id2;
  insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,new_data,new_status) values(auth.uid(),id2,_section_key,'record_created',_data,'draft');
 end if;
 return id2;
end $function$
```

### Ordinal 155 — public.tm_set_publication_status(_record_id uuid, _new_status text, _reason text)

- Result: `boolean`
- Owner: `postgres`
- Language: `plpgsql`
- Kind: `f`
- SECURITY DEFINER: `true`
- Volatility: `v` (VOLATILE)
- Strict: `false`
- Parallel: `u` (UNSAFE)
- Configuration: `search_path=""`
- Raw ACL: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`

```sql
CREATE OR REPLACE FUNCTION public.tm_set_publication_status(_record_id uuid, _new_status text, _reason text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text[]; adm boolean; oldrow private.tm_records%rowtype; over boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid());r:=private.current_club_roles();
 if not(adm or 'chairman'=any(r) or 'team_manager'=any(r)) then raise exception 'Only TM or administrator can change TM publication status'; end if;
 if _new_status not in('approved','archived','draft') then raise exception 'Invalid publication status'; end if;
 if _reason is null or length(btrim(_reason))<3 or length(_reason)>1000 then raise exception 'Reason of 3 to 1000 characters required'; end if;
 select * into oldrow from private.tm_records where id=_record_id for update;
 if not found then raise exception 'TM record not found'; end if;
 over:=adm or 'chairman'=any(r);
 update private.tm_records set publication_status=_new_status,approved_by=case when _new_status='approved' then auth.uid() else null end,approved_at=case when _new_status='approved' then now() else null end,updated_by=auth.uid(),updated_at=now() where id=_record_id;
 insert into private.tm_record_audit(actor_user_id,record_id,section_key,action_key,old_data,new_data,old_status,new_status,is_admin_override,reason)
 values(auth.uid(),_record_id,oldrow.section_key,case when over and not('team_manager'=any(r)) then 'admin_override_publication_'||_new_status else 'publication_'||_new_status end,oldrow.data,oldrow.data,oldrow.publication_status,_new_status,over,btrim(_reason));
 return true;
end $function$
```

## Completeness note

This is one bounded five-routine page. Ordinals are page coordinates from the stated ordering, not immutable identifiers; reconcile exact routine identities against the protected PostgreSQL 17.11 schema-only export when available. This batch does not establish completeness of the full routine inventory or ACL reconciliation.
