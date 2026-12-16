# Production routine definitions — batch 010

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 45.
- Page size 5; prior catalog count 166.

## 1. private.sponsor_eval_can_manage()

- Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_eval_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ select auth.uid() is not null and (private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()) or 'sponsor_lead'=any(private.current_club_roles())) $function$
```

## 2. private.sponsor_proposal_immutable_guard()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_proposal_immutable_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.status = 'accepted' then raise exception 'Accepted proposals are immutable'; end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and old.status = 'accepted' then
    if old.agreement_id is null and new.agreement_id is not null
       and (to_jsonb(new) - 'agreement_id') = (to_jsonb(old) - 'agreement_id') then
      return new;
    end if;
    if to_jsonb(new) is distinct from to_jsonb(old) then
      raise exception 'Accepted proposals are immutable except for initial agreement linking';
    end if;
  end if;
  return new;
end
$function$
```

## 3. private.sponsor_proposal_version_guard()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_proposal_version_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare proposal_id_to_check uuid; proposal_status text;
begin
  if tg_op = 'DELETE' then proposal_id_to_check := old.proposal_id;
  else proposal_id_to_check := new.proposal_id; end if;
  if tg_op = 'UPDATE' and old.proposal_id is distinct from new.proposal_id then
    raise exception 'Proposal version cannot be moved to another proposal';
  end if;
  select p.status into proposal_status from private.sponsor_proposals p
  where p.id = proposal_id_to_check for update;
  if proposal_status is null then raise exception 'Proposal not found for version'; end if;
  if proposal_status = 'accepted' then raise exception 'Versions of accepted proposals are immutable'; end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end
$function$
```

## 4. private.sponsor_workspace_guard()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sponsor_workspace_guard()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare admin boolean; r text[]; before_j jsonb; after_j jsonb; record_key uuid; table_key text; sponsor_request_allowed boolean:=false;
begin
 admin:=private.is_active_platform_admin(auth.uid()); r:=private.current_club_roles();
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if tg_table_name='sponsor_contributions' then
   if tg_op='UPDATE' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r) or 'treasurer'=any(r)) then raise exception 'Not authorized to update sponsor contribution'; end if;
   if tg_op='INSERT' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) then raise exception 'Sponsor Lead or admin required'; end if;
   if tg_op='UPDATE' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r) or 'treasurer'=any(r)) then raise exception 'Not authorized'; end if;
   if tg_op='UPDATE' and (new.receipt_status is distinct from old.receipt_status or new.received_amount_kes is distinct from old.received_amount_kes or new.treasurer_confirmed_by is distinct from old.treasurer_confirmed_by or new.treasurer_confirmed_at is distinct from old.treasurer_confirmed_at) and not (admin or 'treasurer'=any(r)) then raise exception 'Only Treasurer or admin can confirm received money'; end if;
 end if;
 if tg_table_name='sponsor_role_requests' and tg_op='INSERT' and 'sponsor'=any(r) then
   sponsor_request_allowed:=new.requested_by=auth.uid() and new.sponsor_record_id=private.current_sponsor_record_id() and new.target_role='sponsor_lead' and new.status='submitted';
 end if;
 if tg_table_name<>'sponsor_contributions' and not (admin or 'chairman'=any(r) or 'sponsor_lead'=any(r)) and not sponsor_request_allowed then
   if tg_table_name='sponsor_role_requests' and tg_op='UPDATE' and ((new.status is distinct from old.status) and (('media_team'=any(r) and old.target_role='media_team') or ('secretary'=any(r) and old.target_role='secretary'))) then null;
   else raise exception 'Sponsor Lead or Platform Admin required'; end if;
 end if;
 if tg_op='INSERT' then before_j:=null; after_j:=to_jsonb(new); record_key:=new.id;
 elsif tg_op='UPDATE' then before_j:=to_jsonb(old); after_j:=to_jsonb(new); record_key:=new.id;
 else before_j:=to_jsonb(old); after_j:=null; record_key:=old.id; end if;
 table_key:=tg_table_name;
 if admin and tg_op='UPDATE' and before_j is distinct from after_j then
  insert into private.sponsor_workspace_audit(actor_user_id,record_table,record_id,action_key,before_data,after_data,reason)
  values(auth.uid(),table_key,record_key,'admin_override',before_j,after_j,'Administrative override');
 end if;
 if tg_op='DELETE' then return old; end if;
 new.updated_by:=auth.uid(); new.updated_at:=now(); return new;
end $function$
```

## 5. private.sync_public_sponsor(_record_id uuid)

- Owner postgres; PL/pgSQL; returns void; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor(_record_id uuid)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 delete from public.public_partners where id=_record_id;
 insert into public.public_partners(id,name,support_type,public_description,website,fan_offer_text,updated_at)
 select c.id,nullif(btrim(c.data->>'name'),''),nullif(btrim(c.data->>'support_type'),''),
  nullif(btrim(s.public_description),''),
  case when coalesce(c.data->>'website','') ~* '^https?://' then c.data->>'website' else null end,
  case when s.fan_offer_enabled then nullif(btrim(s.fan_offer_text),'') else null end,now()
 from private.club_records c join public.sponsor_public_settings s on s.sponsor_record_id=c.id
 where c.id=_record_id and c.record_type='sponsor' and c.publication_status='approved' and s.show_on_public_wall;
end
$function$
```

## Notes

- These sponsor workspace routines are production catalog evidence; do not execute or modify them as part of evidence extraction.
- Raw ACLs preserved. Effective grants, role inheritance and schema USAGE still require reconciliation.
- No production writes, grants, revokes or candidate migrations were executed.
