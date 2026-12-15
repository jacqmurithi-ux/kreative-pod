# Production function evidence — batch 04 (2026-12-15)

Status: PARTIAL, READ-ONLY CAPTURE. Exact function definitions returned by the production catalogue query and persisted here. This does not complete the function inventory or full baseline.

Project: `owvvimydkjsjlrmnzvdi`
Schema: `private`
Owner for all three functions: `postgres`
SECURITY DEFINER: true for all
Configured search_path: empty (`search_path=""`)
ACL for each: postgres EXECUTE and authenticated EXECUTE; neither grantable.

## private.kp_is_creator_member(p_creator_id uuid) RETURNS boolean

```sql
CREATE OR REPLACE FUNCTION private.kp_is_creator_member(p_creator_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id = p_creator_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
  );
$function$
```

## private.kp_is_marketplace_admin() RETURNS boolean

```sql
CREATE OR REPLACE FUNCTION private.kp_is_marketplace_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from private.kp_marketplace_admins a
    where a.user_id = (select auth.uid()) and a.active
  );
$function$
```

## private.kp_review_product(p_product_id uuid, p_decision text, p_note text) RETURNS jsonb

```sql
CREATE OR REPLACE FUNCTION private.kp_review_product(p_product_id uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_actor uuid:=auth.uid(); v_product public.kp_products%rowtype;
begin
 if v_actor is null or not exists(select 1 from private.kp_marketplace_admins a where a.user_id=v_actor and a.active and a.role in ('operations','moderator','superadmin')) then raise exception 'marketplace reviewer permission required' using errcode='42501'; end if;
 if p_decision not in ('published','rejected') then raise exception 'decision must be published or rejected' using errcode='22023'; end if;
 select * into v_product from public.kp_products where id=p_product_id for update;
 if not found then raise exception 'product not found' using errcode='P0002'; end if;
 if v_product.status not in ('pending_review','rejected') then raise exception 'product is not reviewable' using errcode='55000'; end if;
 if p_decision='published' and not exists(select 1 from public.kp_product_variants v join public.kp_variant_inventory i on i.variant_id=v.id where v.product_id=p_product_id) then raise exception 'product needs at least one variant and inventory record' using errcode='23514'; end if;
 update public.kp_products set status=p_decision,updated_at=now() where id=p_product_id;
 insert into private.kp_marketplace_audit(actor_user_id,action,entity_type,entity_id,details) values(v_actor,'product_'||p_decision,'product',p_product_id,jsonb_build_object('note',left(coalesce(p_note,''),500)));
 return jsonb_build_object('product_id',p_product_id,'status',p_decision);
end; $function$
```

## Limitations
The remaining two marketplace functions from the seven-function inventory still need individually bounded capture/persistence. This batch does not include exact dependencies, effective privilege calculations, relation/trigger definitions, default privileges, or a complete sanitized schema export.

No production writes or candidate SQL changes were made.
