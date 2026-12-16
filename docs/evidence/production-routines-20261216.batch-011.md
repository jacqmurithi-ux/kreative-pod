# Production routine definitions — batch 011

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 50.
- Page size 5; previously counted total 166.

## 1. private.sync_public_sponsor_from_record()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor_from_record()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if tg_op='DELETE' then perform private.sync_public_sponsor(old.id); return old; end if;
 perform private.sync_public_sponsor(new.id); return new;
end
$function$
```

## 2. private.sync_public_sponsor_from_settings()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.sync_public_sponsor_from_settings()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if tg_op='DELETE' then perform private.sync_public_sponsor(old.sponsor_record_id); return old; end if;
 perform private.sync_public_sponsor(new.sponsor_record_id); return new;
end
$function$
```

## 3. private.touch_updated_at()

- Owner postgres; PL/pgSQL; returns trigger; VOLATILE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.touch_updated_at()
 RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $function$
begin new.updated_at := pg_catalog.now(); return new; end;
$function$
```

## 4. private.user_has_active_club_role(_user_id uuid, _role text)

- Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.user_has_active_club_role(_user_id uuid, _role text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select exists(select 1 from private.role_assignments ra
 join private.account_access aa on aa.user_id=ra.user_id
 join auth.users u on u.id=ra.user_id
 where ra.user_id=_user_id and ra.role_key=_role and ra.active
 and aa.status='approved' and u.email_confirmed_at is not null)
$function$
```

## 5. private.valid_club_record_data(_type text, _data jsonb)

- Owner postgres; PL/pgSQL; returns boolean; IMMUTABLE; not SECURITY DEFINER; non-strict; parallel unsafe; search_path=""
- Raw ACL {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.valid_club_record_data(_type text, _data jsonb)
 RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path TO ''
AS $function$
declare v_allowed text[]; v_required text; v_key text; v_value text;
begin
 if _data is null or jsonb_typeof(_data)<>'object' then return false; end if;
 case _type
  when 'player' then v_allowed:=array['name','position','bio','squad_number','date_of_birth','fkf_number']; v_required:='name';
  when 'fixture' then v_allowed:=array['opponent','match_date','venue','result']; v_required:='opponent';
  when 'news' then v_allowed:=array['title','summary','body','category']; v_required:='title';
  when 'sponsor' then v_allowed:=array['name','support_type','details','website']; v_required:='name';
  when 'activity' then v_allowed:=array['title','date','location','details']; v_required:='title';
  else return false;
 end case;
 if not (_data ? v_required) or jsonb_typeof(_data->v_required)<>'string' or length(btrim(_data->>v_required))=0 then return false; end if;
 for v_key in select jsonb_object_keys(_data) loop
  if not (v_key=any(v_allowed)) or jsonb_typeof(_data->v_key)<>'string' then return false; end if;
  v_value:=_data->>v_key;
  if length(v_value)>3000 then return false; end if;
  if v_key='date_of_birth' and v_value<>'' and (length(v_value)<>10 or substring(v_value,5,1)<>'-' or substring(v_value,8,1)<>'-') then return false; end if;
 end loop;
 return true;
end $function$
```

## Notes

- Source bodies retained. SQL and PL/pgSQL body references need review in addition to catalog dependency edges.
- Raw ACLs retained exactly. Effective privileges and default ACL reconciliation remain outstanding.
- No production writes, grants, revokes or candidate migrations were executed.
