# Production routine definitions — batch 013

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 60.
- Page size 5; catalog inventory previously counted 166.

## 1. public.admin_list_access_requests()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.admin_list_access_requests()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_result jsonb;
begin
 if v_uid is null or not private.is_active_platform_admin(v_uid) then raise exception 'Active Platform Admin required' using errcode='42501'; end if;
 select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
 'user_id',u.id,'email',u.email,'email_verified',u.email_confirmed_at is not null,
 'display_name',p.display_name,'status',aa.status,'requested_at',aa.requested_at,
 'decided_at',aa.decided_at,'decided_by',aa.decided_by,
 'role',case when pa.active and u.email_confirmed_at is not null and aa.status='approved' then 'platform_admin' else ra.role_key end
 ) order by case aa.status when 'pending' then 0 else 1 end,aa.requested_at desc),'[]'::jsonb)
 into v_result from private.account_access aa join auth.users u on u.id=aa.user_id
 left join private.user_profiles p on p.user_id=u.id
 left join private.role_assignments ra on ra.user_id=u.id and ra.active
 left join private.platform_admins pa on pa.user_id=u.id;
 return v_result;
end;
$function$
```

## 2. public.admin_set_account_status(_target_user_id uuid, _new_status text, _reason text)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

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
 select aa.status,u.email_confirmed_at is not null into v_old_status,v_verified
 from private.account_access aa join auth.users u on u.id=aa.user_id where aa.user_id=_target_user_id for update of aa;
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

## 3. public.blog_can_manage_current_user()
Owner postgres; SQL; returns boolean; STABLE; not SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.blog_can_manage_current_user()
 RETURNS boolean LANGUAGE sql STABLE SET search_path TO ''
AS $function$
select auth.uid() is not null and private.blog_can_manage();
$function$
```

## 4. public.club_donation_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)
Owner postgres; PL/pgSQL; returns jsonb; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_donation_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)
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

## 5. public.club_get_financial_summary()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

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

## Evidence notes
Raw ACLs and owners are catalog observations; effective privileges and default ACL reconciliation remain separate. Body references require source-level dependency review. No production writes, grants, revokes or candidate migrations were executed.
