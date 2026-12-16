# Production routine definitions — batch 017

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 80.
- Page size 5; catalog inventory previously counted 166.

## 1. public.homepage_hero_cron_authorized(_token text)
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_cron_authorized(_token text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select _token is not null and length(_token)>=64 and _token=(
 select decrypted_secret from vault.decrypted_secrets where name='homepage_hero_cron_token' limit 1)
$function$
```

## 2. public.homepage_hero_expire(_slide_id uuid)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_expire(_slide_id uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v public.homepage_hero_slides%rowtype;
begin
 if coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then raise exception 'Service role required'; end if;
 select * into v from public.homepage_hero_slides where id=_slide_id and ends_at is not null and ends_at<=now() for update;
 if not found then return false; end if;
 insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(null,v.id,v.caption,'expired');
 delete from public.homepage_hero_slides where id=v.id;
 return true;
end
$function$
```

## 3. public.homepage_hero_expire_from_workspace(_slide_id uuid)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_expire_from_workspace(_slide_id uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v public.homepage_hero_slides%rowtype;
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 select * into v from public.homepage_hero_slides where id=_slide_id and ends_at is not null and ends_at<=now() for update;
 if not found then return false; end if;
 insert into private.homepage_hero_audit(actor_user_id,slide_id,caption,action_key) values(auth.uid(),v.id,v.caption,'expired');
 delete from public.homepage_hero_slides where id=v.id;
 return true;
end
$function$
```

## 4. public.homepage_hero_expired_paths()
Owner postgres; PL/pgSQL; returns TABLE(slide_id uuid,image_path text,caption text); VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_expired_paths()
 RETURNS TABLE(slide_id uuid,image_path text,caption text) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or not public.homepage_hero_can_manage() then raise exception 'Admin or Media Team access required'; end if;
 return query select s.id,s.image_path,s.caption from public.homepage_hero_slides s
 where s.ends_at is not null and s.ends_at<=now() order by s.ends_at;
end
$function$
```

## 5. public.homepage_hero_is_current_user_platform_admin()
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.homepage_hero_is_current_user_platform_admin()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
select auth.uid() is not null and private.is_active_platform_admin(auth.uid())
$function$
```

## Notes
The cron authorization routine references Vault's decrypted secret view. This is a schema dependency observation; secret values were not retrieved. Raw ACLs are not effective privilege results. No production writes, grants, revokes or candidate migrations were executed.
