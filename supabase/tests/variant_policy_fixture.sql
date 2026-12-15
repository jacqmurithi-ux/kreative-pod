-- Disposable contract fixture for the variant RLS policy migration.
-- The production kp_product_variants table is not part of the review foundation;
-- this supplies only the columns referenced by the policy migration and tests.
begin;
create table if not exists public.kp_product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  title text not null,
  sku text,
  status text not null default 'active'
);
alter table public.kp_product_variants enable row level security;
grant select, insert, update on public.kp_product_variants to authenticated;
drop policy if exists kp_variants_fixture_read on public.kp_product_variants;
create policy kp_variants_fixture_read on public.kp_product_variants
for select to authenticated
using (private.kp_is_creator_member(creator_id) or (select private.kp_is_marketplace_admin()));
commit;
