# Production routine definitions — batch 001

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: schemas public/private, sorted by schema, routine name, identity arguments; LIMIT 5 OFFSET 0.
- Method: read-only pg_proc/pg_namespace/pg_language query. Definitions obtained with pg_get_functiondef.
- Page size: 5. Total inventory previously counted: 166 routines (58 private, 108 public).
- This page is an exact transcription of the returned bounded result. Continue in pages of five and persist each before requesting the next page.

## 1. private.blog_can_manage()

- Owner: postgres
- Language: sql; kind: function; result: boolean
- Security definer: true; volatility: stable; strict: false; parallel: unsafe
- Configuration: search_path=""
- Raw ACL: {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.blog_can_manage()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null
    and (
      private.is_active_platform_admin(auth.uid())
      or private.current_club_roles() && array['chairman','secretary','media_team']::text[]
    );
$function$
```

## 2. private.blog_set_updated_at()

- Owner: postgres
- Language: plpgsql; kind: function; result: trigger
- Security definer: false; volatility: volatile; strict: false; parallel: unsafe
- Configuration: search_path=""
- Raw ACL: {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.blog_set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$function$
```

## 3. private.can_access_sponsor_agreement(_agreement_id uuid)

- Owner: postgres
- Language: sql; kind: function; result: boolean
- Security definer: true; volatility: stable; strict: false; parallel: unsafe
- Configuration: search_path=""
- Raw ACL: {postgres=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_agreement(_agreement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select auth.uid() is not null
   and private.can_access_sponsor_workspace('lead')
   and exists(select 1 from private.sponsor_agreements a where a.id=_agreement_id)
$function$
```

## 4. private.can_access_sponsor_agreement_object(_name text, _operation text)

- Owner: postgres
- Language: plpgsql; kind: function; result: boolean
- Security definer: true; volatility: stable; strict: false; parallel: unsafe
- Configuration: search_path=""
- Raw ACL: {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_agreement_object(_name text, _operation text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  agreement_id uuid;
  is_admin boolean;
  current_roles text[];
begin
  if auth.uid() is null or _name is null then
    return false;
  end if;

  if split_part(_name, '/', 1) !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;

  agreement_id := split_part(_name, '/', 1)::uuid;
  if not exists (select 1 from private.sponsor_agreements a where a.id = agreement_id) then
    return false;
  end if;

  is_admin := private.is_active_platform_admin(auth.uid());
  current_roles := private.current_club_roles();

  if _operation = 'read' then
    return is_admin
      or 'chairman' = any(current_roles)
      or 'sponsor_lead' = any(current_roles)
      or 'treasurer' = any(current_roles);
  elsif _operation in ('insert', 'update') then
    return is_admin
      or 'chairman' = any(current_roles)
      or 'sponsor_lead' = any(current_roles);
  elsif _operation = 'delete' then
    return is_admin or 'chairman' = any(current_roles);
  end if;

  return false;
end
$function$
```

## 5. private.can_access_sponsor_mockup(_name text, _operation text)

- Owner: postgres
- Language: plpgsql; kind: function; result: boolean
- Security definer: true; volatility: stable; strict: false; parallel: unsafe
- Configuration: search_path=""
- Raw ACL: {postgres=X/postgres,authenticated=X/postgres}

```sql
CREATE OR REPLACE FUNCTION private.can_access_sponsor_mockup(_name text, _operation text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null then return false; end if;
 if not (private.is_active_platform_admin(auth.uid()) or 'sponsor_lead'=any(private.current_club_roles()) or 'chairman'=any(private.current_club_roles())) then return false; end if;
 if _operation='read' then return exists(select 1 from public.sponsor_mockups m where m.storage_path=_name); end if;
 if _operation='insert' then return split_part(_name,'/',1)=auth.uid()::text and not exists(select 1 from public.sponsor_mockups m where m.storage_path=_name); end if;
 if _operation='delete' then return private.is_active_platform_admin(auth.uid()) or 'chairman'=any(private.current_club_roles()) or 'sponsor_lead'=any(private.current_club_roles()); end if;
 return false;
end $function$
```

## Reconciliation notes

- This batch contains general club/sponsor routines as they sort before marketplace routines. The inventory is database-wide for public/private schemas, not limited to kp/shop prefixes.
- Do not infer effective EXECUTE from raw ACL alone. Reconcile with acldefault, default ACLs, membership inheritance, schema USAGE and has_function_privilege.
- The captured page does not establish full dependency closure of SQL or PL/pgSQL bodies.
- No production writes, grants, revokes or candidate migrations were executed.
