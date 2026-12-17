create or replace function public.kp_list_product_media_for_review()
returns table (
  id uuid, product_id uuid, creator_id uuid, staging_object_path text,
  alt_text text, created_at timestamptz, product_title text, creator_name text
)
language plpgsql
security definer
set search_path=''
as $$
begin
  if auth.uid() is null or not private.kp_is_marketplace_admin() then
    raise exception 'marketplace administrator required' using errcode='42501';
  end if;
  return query
    select m.id,m.product_id,m.creator_id,m.staging_object_path,m.alt_text,m.created_at,
           p.title,c.display_name
    from public.kp_product_media m
    join public.kp_products p on p.id=m.product_id
    join public.kp_creators c on c.id=m.creator_id
    where m.status='pending'
    order by m.created_at asc;
end;
$$;
revoke all on function public.kp_list_product_media_for_review() from public,anon;
grant execute on function public.kp_list_product_media_for_review() to authenticated;
