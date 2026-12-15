-- KREATIVE POD product media — review-only migration
-- NOT APPROVED / NOT EXECUTED. Depends on marketplace foundation and creator onboarding addendum.
begin;

create table if not exists public.kp_product_media (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  byte_size integer not null check (byte_size between 1 and 8388608),
  alt_text text not null check (length(btrim(alt_text)) between 1 and 180),
  sort_order integer not null default 0 check (sort_order between 0 and 20),
  moderation_state text not null default 'pending' check (moderation_state in ('pending','approved','rejected','removed')),
  is_primary boolean not null default false,
  uploaded_by uuid not null references auth.users(id) on delete restrict,
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  moderation_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (product_id, creator_id) references public.kp_products(id, creator_id) on delete restrict
);
create index if not exists kp_product_media_public_idx
  on public.kp_product_media(product_id, moderation_state, is_primary desc, sort_order)
  where moderation_state = 'approved';
create index if not exists kp_product_media_creator_idx
  on public.kp_product_media(creator_id, created_at desc);

alter table public.kp_product_media enable row level security;
revoke all on public.kp_product_media from anon, authenticated;
grant select on public.kp_product_media to authenticated;
create policy kp_product_media_creator_read on public.kp_product_media
for select to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());

-- Private upload bucket. Upload URLs are minted only by the trusted Edge Function.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('kp-product-media','kp-product-media',false,8388608,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = false,
  file_size_limit = 8388608,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

-- No browser role receives direct object list/read/write privileges through
-- storage.objects policies. Trusted Edge Function uses service_role and short-lived
-- signed upload/download URLs. Never make this bucket public.
revoke all on public.kp_product_media from public;
commit;
