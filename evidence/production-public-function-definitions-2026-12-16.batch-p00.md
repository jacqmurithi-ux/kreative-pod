# Production public function definitions — batch P00 (offset 0)

PostgreSQL 17.11; read-only catalogue extraction on 2026-12-16. Eight records returned, ordered by proname/OID. All owners postgres; non-leakproof, non-strict, parallel unsafe; search_path is set to empty on all eight.

Query:
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
order by p.proname,p.oid limit 8 offset 0;
```

## Function catalogue metadata and raw ACLs

| OID | Routine | Identity arguments | Owner | Security | Volatility | Raw proacl |
|---:|---|---|---|---|---|---|
| 17767 | admin_assign_club_role | _target_user_id uuid, _new_role text, _reason text | postgres | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 17768 | admin_get_audit_events | _limit integer | postgres | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 17765 | admin_list_access_requests | — | postgres | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 17766 | admin_set_account_status | _target_user_id uuid, _new_status text, _reason text | postgres | DEFINER | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21361 | blog_can_manage_current_user | — | postgres | INVOKER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 21889 | club_donation_finalize_payment | _reference text, _amount_minor bigint, _currency text, _provider_payload jsonb | postgres | DEFINER | volatile | {postgres=X/postgres,service_role=X/postgres} |
| 18100 | club_get_financial_summary | — | postgres | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| 17934 | club_get_workspace_bundle | — | postgres | DEFINER | stable | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |

All eight: prosecdef/provolatile values above; proleakproof=false; proisstrict=false; proparallel='u'; proconfig={search_path=""}.

## Exact definitions

### OID 17767 — public.admin_assign_club_role
```sql
CREATE OR REPLACE FUNCTION public.admin_assign_club_role(_target_user_id uuid, _new_role text, _reason text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_actor uuid := auth.uid(); v_status text; v_verified boolean; v_old_roles jsonb;
begin
 if v_actor is null or not private.is_active_platform_admin(v_actor) then raise exception 'Active Platform Admin required' using errcode = '42501'; end if;
 if _target_user_id is null or _target_user_id = v_actor then raise exception 'Invalid target account' using errcode = '22023'; end if;
 if _new_role not in ('chairman','vice_chairman','secretary','team_manager','treasurer','coach','sponsor_lead','sponsor','media_team') then raise exception 'Unsupported club role' using errcode = '22023'; end if;
 if _reason is null or length(pg_catalog.btrim(_reason)) < 3 or length(_reason) > 1000 then raise exception 'A reason of 3 to 1000 characters is required' using errcode = '22023'; end if;
 select aa.status,u.email_confirmed_at is not null into v_status,v_verified from private.account_access aa join auth.users u on u.id=aa.user_id where aa.user_id=_target_user_id for update of aa;
 if not found then raise exception 'Access request not found' using errcode = 'P0002'; end if;
 if v_status<>'approved' or not coalesce(v_verified,false) then raise exception 'Target must be email-verified and approved first' using errcode = '22023'; end if;
 select coalesce(pg_catalog.jsonb_agg(role_key order by role_key),'[]'::jsonb) into v_old_roles from private.role_assignments where user_id=_target_user_id and active;
 update private.role_assignments set active=false,revoked_at=pg_catalog.now(),revoked_by=v_actor where user_id=_target_user_id and active;
 insert into private.role_assignments(user_id,role_key,assigned_by,reason) values(_target_user_id,_new_role,v_actor,_reason);
 insert into private.audit_events(actor_user_id,target_user_id,action_key,old_value,new_value,reason)
 values(v_actor,_target_user_id,'club_role_changed',pg_catalog.jsonb_build_object('roles',v_old_roles),pg_catalog.jsonb_build_object('role',_new_role),_reason);
 return pg_catalog.jsonb_build_object('ok',true,'old_roles',v_old_roles,'new_role',_new_role);
end;
$function$
```

### OID 17768 — public.admin_get_audit_events
```sql
CREATE OR REPLACE FUNCTION public.admin_get_audit_events(_limit integer DEFAULT 100)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_result jsonb;
begin
 if v_actor is null or not private.is_active_platform_admin(v_actor) then raise exception 'Active Platform Admin required' using errcode='42501'; end if;
 if _limit is null or _limit<1 or _limit>500 then raise exception 'Limit must be between 1 and 500' using errcode='22023'; end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
 'id',e.id,'actor_user_id',e.actor_user_id,'actor_email',actor.email,'target_user_id',e.target_user_id,
 'target_email',target.email,'action',e.action_key,'old_value',e.old_value,'new_value',e.new_value,
 'reason',e.reason,'timestamp',e.created_at) order by e.created_at desc),'[]'::jsonb)
 into v_result from (select * from private.audit_events order by created_at desc limit _limit) e
 left join auth.users actor on actor.id=e.actor_user_id left join auth.users target on target.id=e.target_user_id;
 return v_result;
end;
$function$
```

### OID 17765 — public.admin_list_access_requests
```sql
CREATE OR REPLACE FUNCTION public.admin_list_access_requests()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_uid uuid:=auth.uid(); v_result jsonb;
begin
 if v_uid is null or not private.is_active_platform_admin(v_uid) then raise exception 'Active Platform Admin required' using errcode='42501'; end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
 'user_id',u.id,'email',u.email,'email_verified',u.email_confirmed_at is not null,'display_name',p.display_name,
 'status',aa.status,'requested_at',aa.requested_at,'decided_at',aa.decided_at,'decided_by',aa.decided_by,
 'role',case when pa.active and u.email_confirmed_at is not null and aa.status='approved' then 'platform_admin' else ra.role_key end
 ) order by case aa.status when 'pending' then 0 else 1 end,aa.requested_at desc),'[]'::jsonb)
 into v_result from private.account_access aa join auth.users u on u.id=aa.user_id
 left join private.user_profiles p on p.user_id=u.id left join private.role_assignments ra on ra.user_id=u.id and ra.active
 left join private.platform_admins pa on pa.user_id=u.id;
 return v_result;
end;
$function$
```

### OID 17766 — public.admin_set_account_status
```sql
CREATE OR REPLACE FUNCTION public.admin_set_account_status(_target_user_id uuid, _new_status text, _reason text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_old_status text; v_verified boolean; v_old_roles jsonb;
begin
 if v_actor is null or not private.is_active_platform_admin(v_actor) then raise exception 'Active Platform Admin required' using errcode='42501'; end if;
 if _new_status not in ('approved','rejected','suspended','revoked') then raise exception 'Unsupported account status' using errcode='22023'; end if;
 if _target_user_id is null or _target_user_id=v_actor then raise exception 'Invalid target account' using errcode='22023'; end if;
 if _reason is null or length(pg_catalog.btrim(_reason))<3 or length(_reason)>1000 then raise exception 'A reason of 3 to 1000 characters is required' using errcode='22023'; end if;
 select aa.status,u.email_confirmed_at is not null into v_old_status,v_verified from private.account_access aa
 join auth.users u on u.id=aa.user_id where aa.user_id=_target_user_id for update of aa;
 if not found then raise exception 'Access request not found' using errcode='P0002'; end if;
 if _new_status='approved' and not coalesce(v_verified,false) then raise exception 'Email verification is required before approval' using errcode='22023'; end if;
 update private.account_access set status=_new_status,decided_at=pg_catalog.now(),decided_by=v_actor,decision_reason=_reason where user_id=_target_user_id;
 if _new_status in ('rejected','revoked') then
  select coalesce(pg_catalog.jsonb_agg(role_key order by role_key),'[]'::jsonb) into v_old_roles from private.role_assignments where user_id=_target_user_id and active;
  update private.role_assignments set active=false,revoked_at=pg_catalog.now(),revoked_by=v_actor where user_id=_target_user_id and active;
  if pg_catalog.jsonb_array_length(v_old_roles)>0 then
   insert into private.audit_events(actor_user_id,target_user_id,action_key,old_value,new_value,reason)
   values(v_actor,_target_user_id,'club_role_changed',pg_catalog.jsonb_build_object('roles',v_old_roles),pg_catalog.jsonb_build_object('roles','[]'::jsonb),_reason);
  end if;
 end if;
 insert into private.audit_events(actor_user_id,target_user_id,action_key,old_value,new_value,reason)
 values(v_actor,_target_user_id,'account_status_changed',pg_catalog.jsonb_build_object('status',v_old_status),pg_catalog.jsonb_build_object('status',_new_status),_reason);
 return pg_catalog.jsonb_build_object('ok',true,'old_status',v_old_status,'new_status',_new_status);
end;
$function$
```

### OID 21361 — public.blog_can_manage_current_user
```sql
CREATE OR REPLACE FUNCTION public.blog_can_manage_current_user()
 RETURNS boolean LANGUAGE sql STABLE SET search_path TO ''
AS $function$ select auth.uid() is not null and private.blog_can_manage(); $function$
```

### OID 21889 — public.club_donation_finalize_payment
```sql
CREATE OR REPLACE FUNCTION public.club_donation_finalize_payment(_reference text,_amount_minor bigint,_currency text,_provider_payload jsonb)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_donation public.club_donations%rowtype;
begin
 select * into v_donation from public.club_donations where reference=_reference for update;
 if not found then raise exception 'Unknown donation reference'; end if;
 if _currency<>'KES' or _amount_minor<>round(v_donation.amount_kes*100)::bigint then raise exception 'Donation amount or currency mismatch'; end if;
 if v_donation.status='success' then return jsonb_build_object('status','success','already_finalized',true); end if;
 update public.club_donations set status='success',provider_payload=_provider_payload,verified_at=now() where id=v_donation.id;
 return jsonb_build_object('status','success','already_finalized',false);
end;
$function$
```

### OID 18100 — public.club_get_financial_summary
```sql
CREATE OR REPLACE FUNCTION public.club_get_financial_summary()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; chair boolean; treas boolean; sec boolean; summary jsonb;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 chair:=coalesce('chairman'=any(r),false); treas:=coalesce('treasurer'=any(r),false); sec:=coalesce('secretary'=any(r),false);
 if not(adm or chair or sec or treas) then raise exception 'Finance summary access required' using errcode='42501'; end if;
 summary:=jsonb_build_object('currency','KES',
 'approved_income_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger where entry_type='income'),0),
 'approved_expenses_kes',coalesce(-(select sum(amount_kes) from private.club_financial_ledger where entry_type in('expense','expense_reversal','adjustment')),0),
 'balance_kes',coalesce((select sum(amount_kes) from private.club_financial_ledger),0),
 'pending_expenses_count',(select count(*) from private.club_financial_expenses where status='pending'),
 'pending_expenses_kes',coalesce((select sum(amount_kes) from private.club_financial_expenses where status='pending'),0));
 if adm or chair or treas then
  summary:=summary||jsonb_build_object('ledger',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'entry_type',l.entry_type,'amount_kes',l.amount_kes,'description',l.description,'created_at',l.created_at,'approved_by',l.approved_by) order by l.created_at desc) from (select * from private.club_financial_ledger order by created_at desc limit 25) l),'[]'::jsonb));
 else summary:=summary||jsonb_build_object('ledger','[]'::jsonb); end if;
 return summary;
end $function$
```

### OID 17934 — public.club_get_workspace_bundle
```sql
CREATE OR REPLACE FUNCTION public.club_get_workspace_bundle()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare r text[]; adm boolean; chair boolean; tm boolean; welfare boolean;
begin
 if auth.uid() is null then raise exception 'Sign-in required'; end if;
 adm:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 chair:='chairman'=any(r); tm:='team_manager'=any(r); welfare:='player_welfare'=any(r);
 if not adm and coalesce(array_length(r,1),0)=0 then raise exception 'Approved active club role required'; end if;
 if not adm and 'sponsor'=any(r) then
  return jsonb_build_object('roles',to_jsonb(r),'is_platform_admin',false,'can_approve',false,'records','[]'::jsonb,'tm_records','[]'::jsonb);
 end if;
 return jsonb_build_object('roles',to_jsonb(r),'is_platform_admin',adm,
 'can_approve',adm or (private.role_can_approve_record(r,'player') or private.role_can_approve_record(r,'fixture') or private.role_can_approve_record(r,'activity') or private.role_can_approve_record(r,'news') or private.role_can_approve_record(r,'sponsor')),
 'records',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'record_type',c.record_type,'data',c.data,'publication_status',c.publication_status,'created_at',c.created_at,'updated_at',c.updated_at,'approved_at',c.approved_at,'can_approve',adm or private.role_can_approve_record(r,c.record_type))
 from private.club_records c where adm or chair or (private.role_can_manage_record(r,c.record_type) and private.can_manage_club_record(r,false,c.created_by))),'[]'::jsonb),
 'tm_records',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'record_type','tm_'||t.section_key,'section_key',t.section_key,'data',t.data,'publication_status',t.publication_status,'created_at',t.created_at,'updated_at',t.updated_at,'approved_at',t.approved_at,'can_approve',adm or chair or tm)
 from private.tm_records t where adm or chair or tm or (welfare and t.section_key='discipline_welfare') or ('treasurer'=any(r) and t.section_key='transport_logistics' and lower(coalesce(t.data->>'treasurer_submission','')) like 'submitted%')),'[]'::jsonb));
end
$function$
```

## Capture limitations
This is a curated persisted representation of the connector-returned definitions, not a byte-preserving dump. Reconcile every routine with the authorized client-side pg_dump. Public-function pagination is 108 total; this is offset 0 only. Continue offsets 8,16,...,104, with final-page count verification. Effective EXECUTE matrix must be separately saved in the same bounded pages.

No production writes, grants, revokes, candidate migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
