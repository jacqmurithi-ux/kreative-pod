-- Read-only structural/security assertions for the marketplace media migration.
-- Run after applying the migration in an isolated Supabase test project.
begin;

do $$
declare
  v_count integer;
begin
  select count(*) into v_count from storage.buckets
  where id in ('kp-product-media-staging','kp-product-media');
  if v_count <> 2 then raise exception 'Expected exactly two dedicated marketplace buckets'; end if;

  if not exists (select 1 from storage.buckets where id='kp-product-media-staging' and public=false and file_size_limit=5242880) then
    raise exception 'Staging bucket must be private and limited to 5 MiB';
  end if;
  if not exists (select 1 from storage.buckets where id='kp-product-media' and public=true and file_size_limit=5242880) then
    raise exception 'Published media bucket must be public and limited to 5 MiB';
  end if;

  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='kp_public_media_admin_insert') then
    raise exception 'Public bucket must reject non-admin uploads';
  end if;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='kp_staging_creator_insert') then
    raise exception 'Staging uploads must be creator-scoped';
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='kp_product_media' and policyname='kp_product_media_public_published_read') then
    raise exception 'Public metadata must be limited to approved media on published products';
  end if;

  select count(*) into v_count from pg_policies
  where schemaname='storage' and tablename='objects'
    and policyname like 'kp\_%' escape '\';
  if v_count <> 6 then raise exception 'Expected six isolated marketplace storage policies, got %',v_count; end if;


  -- Creator staging SELECT and DELETE must bind both path folders to the
  -- authenticated creator's own product. Membership on folder 1 alone is
  -- insufficient: a guessed folder 2 must not expose another creator's file.
  if not exists (
    select 1 from pg_policies
    where schemaname='storage' and tablename='objects'
      and policyname='kp_staging_creator_read'
      and coalesce(qual,'') ilike '%kp_products%'
      and coalesce(qual,'') ilike '%creator_id%'
      and coalesce(qual,'') ilike '%foldername%'
  ) then raise exception 'Staging SELECT must enforce creator/product path ownership'; end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='storage' and tablename='objects'
      and policyname='kp_staging_creator_delete'
      and coalesce(qual,'') ilike '%kp_products%'
      and coalesce(qual,'') ilike '%creator_id%'
      and coalesce(qual,'') ilike '%foldername%'
  ) then raise exception 'Staging DELETE must enforce creator/product path ownership'; end if;

  if exists (
    select 1 from pg_policies
    where schemaname='storage' and tablename='objects'
      and policyname like 'kp\_%'
      and coalesce(qual,'')||coalesce(with_check,'') ilike '%shop-product%'
  ) then raise exception 'Marketplace storage policies must not reference legacy shop buckets'; end if;
end $$;

rollback;
