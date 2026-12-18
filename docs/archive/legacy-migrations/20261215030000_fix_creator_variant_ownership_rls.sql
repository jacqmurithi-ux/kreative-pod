-- ARCHIVED: superseded legacy migration from the pre-KP2 schema.
-- Not an active Supabase migration. The KP2 foundation defines the current
-- variant ownership policies using public.kp_is_creator_member(uuid).
-- Preserved for audit/history only; do not apply to KP2 or production.

-- KREATIVE POD: enforce parent-product ownership in variant RLS checks.
-- Safe, scoped change: only the three creator-managed variant policies are replaced.
begin;

drop policy if exists kp_variants_creator_insert on public.kp_product_variants;
create policy kp_variants_creator_insert
on public.kp_product_variants
for insert
to authenticated
with check (
  private.kp_is_creator_member(creator_id)
  and exists (
    select 1
    from public.kp_products p
    where p.id = kp_product_variants.product_id
      and p.creator_id = kp_product_variants.creator_id
      and p.status in ('draft', 'pending_review')
  )
);

drop policy if exists kp_variants_creator_update on public.kp_product_variants;
create policy kp_variants_creator_update
on public.kp_product_variants
for update
to authenticated
using (
  private.kp_is_creator_member(creator_id)
  or (select private.kp_is_marketplace_admin())
)
with check (
  (
    private.kp_is_creator_member(creator_id)
    or (select private.kp_is_marketplace_admin())
  )
  and exists (
    select 1
    from public.kp_products p
    where p.id = kp_product_variants.product_id
      and p.creator_id = kp_product_variants.creator_id
      and p.status in ('draft', 'pending_review', 'rejected')
  )
);

commit;
