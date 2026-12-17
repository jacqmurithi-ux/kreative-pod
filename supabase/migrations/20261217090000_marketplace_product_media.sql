-- Marketplace product media: isolated staging and public publication buckets.
-- This migration is intentionally separate from all legacy club-shop storage.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('kp-product-media-staging', 'kp-product-media-staging', false, 5242880,
   array['image/jpeg','image/png','image/webp']),
  ('kp-product-media', 'kp-product-media', true, 5242880,
   array['image/jpeg','image/png','image/webp']);

create unique index kp_products_id_creator_id_media_fk_idx
  on public.kp_products(id, creator_id);

create table public.kp_product_media (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete cascade,
  creator_id uuid not null references public.kp_creators(id) on delete cascade,
  staging_object_path text not null unique,
  public_object_path text unique,
  alt_text text not null,
  display_order integer not null default 0 check (display_order >= 0),
  is_primary boolean not null default false,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected','removed')),
  uploaded_by uuid not null default auth.uid(),
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint kp_product_media_product_creator_fk
    foreign key (product_id, creator_id)
    references public.kp_products(id, creator_id)
    on delete cascade,
  constraint kp_product_media_public_path_state
    check (
      (status = 'approved' and public_object_path is not null)
      or (status <> 'approved' and public_object_path is null)
    ),
  constraint kp_product_media_public_path_bucket
    check (public_object_path is null or public_object_path !~ '^/')
);

create index kp_product_media_product_order_idx
  on public.kp_product_media(product_id, display_order, created_at);
create index kp_product_media_creator_status_idx
  on public.kp_product_media(creator_id, status, created_at desc);
create unique index kp_product_media_one_primary_idx
  on public.kp_product_media(product_id) where is_primary and status='approved';

alter table public.kp_product_media enable row level security;

grant select on public.kp_product_media to anon, authenticated;
grant insert, update, delete on public.kp_product_media to authenticated;


create policy kp_product_media_public_published_read
on public.kp_product_media for select to anon, authenticated
using (
  status='approved'
  and public_object_path is not null
  and exists (
    select 1 from public.kp_products p
    join public.kp_creators c on c.id=p.creator_id
    where p.id=kp_product_media.product_id
      and p.status='published' and c.status='active'
  )
);

create policy kp_product_media_creator_read
on public.kp_product_media for select to authenticated
using (private.kp_is_creator_member(creator_id));

create policy kp_product_media_creator_insert
on public.kp_product_media for insert to authenticated
with check (
  status='pending' and public_object_path is null
  and uploaded_by=(select auth.uid())
  and private.kp_is_creator_member(creator_id)
  and exists (
    select 1 from public.kp_products p
    where p.id=product_id and p.creator_id=creator_id
      and p.status in ('draft','published')
  )
);

create policy kp_product_media_creator_update_pending
on public.kp_product_media for update to authenticated
using (status='pending' and private.kp_is_creator_member(creator_id))
with check (
  status='pending' and public_object_path is null
  and private.kp_is_creator_member(creator_id)
);

create policy kp_product_media_creator_delete_pending
on public.kp_product_media for delete to authenticated
using (status='pending' and private.kp_is_creator_member(creator_id));

create policy kp_product_media_admin_all
on public.kp_product_media for all to authenticated
using (private.kp_is_marketplace_admin())
with check (private.kp_is_marketplace_admin());

-- Staging objects use {creator_uuid}/{product_uuid}/{random-file-name}.
create policy kp_staging_creator_read
on storage.objects for select to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
      and exists (
        select 1 from public.kp_products p
        where p.id=((storage.foldername(name))[2])::uuid
          and p.creator_id=((storage.foldername(name))[1])::uuid
      )
    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
      and exists (
        select 1 from public.kp_products p
        where p.id=((storage.foldername(name))[2])::uuid
          and p.creator_id=((storage.foldername(name))[1])::uuid
      )
    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
      and exists (
        select 1 from public.kp_products p
        where p.id=((storage.foldername(name))[2])::uuid
          and p.creator_id=((storage.foldername(name))[1])::uuid
      )
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;

      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
      and exists (
        select 1 from public.kp_products p
        where p.id=((storage.foldername(name))[2])::uuid
          and p.creator_id=((storage.foldername(name))[1])::uuid
      )
    )
  )
);

create policy kp_staging_creator_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media-staging'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f-]{36}$'
  and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
  and exists (
    select 1 from public.kp_products p
    where p.id=((storage.foldername(name))[2])::uuid
      and p.creator_id=((storage.foldername(name))[1])::uuid
      and p.status in ('draft','published')
  )
);

create policy kp_staging_creator_delete
on storage.objects for delete to authenticated
using (
  bucket_id='kp-product-media-staging'
  and (
    private.kp_is_marketplace_admin()
    or (
      (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
      and private.kp_is_creator_member(((storage.foldername(name))[1])::uuid)
    )
  )
);

-- The public bucket is readable by anyone. Only marketplace admins may
-- place objects here; creators can never upload directly into it.
create policy kp_public_media_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id='kp-product-media'
  and private.kp_is_marketplace_admin()
);

create policy kp_public_media_admin_update
on storage.objects for update to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin())
with check (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

create policy kp_public_media_admin_delete
on storage.objects for delete to authenticated
using (bucket_id='kp-product-media' and private.kp_is_marketplace_admin());

commit;
