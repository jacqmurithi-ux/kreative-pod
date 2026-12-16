# Production routine definitions — batch 014

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: public/private schemas sorted schema/name/identity arguments; LIMIT 5 OFFSET 65.
- Page size 5; catalog inventory previously counted 166.

## 1. public.club_get_workspace_bundle()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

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
 return jsonb_build_object(
 'roles',to_jsonb(r),'is_platform_admin',adm,
 'can_approve',adm or (private.role_can_approve_record(r,'player') or private.role_can_approve_record(r,'fixture') or private.role_can_approve_record(r,'activity') or private.role_can_approve_record(r,'news') or private.role_can_approve_record(r,'sponsor')),
 'records',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'record_type',c.record_type,'data',c.data,'publication_status',c.publication_status,'created_at',c.created_at,'updated_at',c.updated_at,'approved_at',c.approved_at,'can_approve',adm or private.role_can_approve_record(r,c.record_type))
 from private.club_records c where adm or chair or (private.role_can_manage_record(r,c.record_type) and private.can_manage_club_record(r,false,c.created_by))),'[]'::jsonb),
 'tm_records',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'record_type','tm_'||t.section_key,'section_key',t.section_key,'data',t.data,'publication_status',t.publication_status,'created_at',t.created_at,'updated_at',t.updated_at,'approved_at',t.approved_at,'can_approve',adm or chair or tm)
 from private.tm_records t where adm or chair or tm or (welfare and t.section_key='discipline_welfare') or ('treasurer'=any(r) and t.section_key='transport_logistics' and lower(coalesce(t.data->>'treasurer_submission','')) like 'submitted%')),'[]'::jsonb));
end
$function$
```

## 2. public.club_news_can_manage()
Owner postgres; SQL; returns boolean; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_news_can_manage()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ select auth.uid() is not null and (private.is_active_platform_admin(auth.uid()) or private.current_club_roles() && array['media_team']::text[]) $function$
```

## 3. public.club_news_delete(_id uuid)
Owner postgres; PL/pgSQL; returns boolean; VOLATILE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_news_delete(_id uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$ begin if not public.club_news_can_manage() then raise exception 'Secretary or Media Team access required' using errcode='42501'; end if; delete from public.club_news where id=_id; return found; end $function$
```

## 4. public.club_news_manage_list()
Owner postgres; PL/pgSQL; returns jsonb; STABLE; SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_news_manage_list()
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$ begin if not public.club_news_can_manage() then raise exception 'Media Team access required' using errcode='42501'; end if; return coalesce((select jsonb_agg(to_jsonb(n) order by n.updated_at desc) from public.club_news n),'[]'::jsonb); end $function$
```

## 5. public.club_news_public_list()
Owner postgres; SQL; returns jsonb; STABLE; not SECURITY DEFINER; search_path=""; raw ACL {postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}.

```sql
CREATE OR REPLACE FUNCTION public.club_news_public_list()
 RETURNS jsonb LANGUAGE sql STABLE SET search_path TO ''
AS $function$ select coalesce((select jsonb_agg(to_jsonb(n) order by n.published_at desc,n.created_at desc) from (select id,title,body,poster_path,published_at,created_at from public.club_news where status='published' order by published_at desc,created_at desc limit 3) n),'[]'::jsonb) $function$
```

## Notes
Raw ACLs and owners are catalog observations; effective privileges, schema USAGE and default ACL reconciliation remain separate. Body references require source-level dependency review. No production writes, grants, revokes or candidate migrations were executed.
