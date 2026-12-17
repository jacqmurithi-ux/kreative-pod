-- Admin-only product media moderation. Public object must be copied by an
-- authenticated marketplace admin before this RPC records approval.
create or replace function public.kp_review_product_media(
  p_media_id uuid,
  p_decision text,
  p_public_object_path text default null,
  p_review_note text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_media public.kp_product_media%rowtype;
begin
  if v_actor is null or not private.kp_is_marketplace_admin() then
    raise exception 'marketplace administrator required' using errcode='42501';
  end if;
  if p_decision is null or p_decision not in ('approved','rejected','removed') then
    raise exception 'unsupported media decision' using errcode='22023';
  end if;
  if p_review_note is not null and length(p_review_note)>2000 then
    raise exception 'review note too long' using errcode='22023';
  end if;

  select * into v_media
  from public.kp_product_media
  where id=p_media_id
  for update;
  if not found then raise exception 'media record not found' using errcode='P0002'; end if;

  if p_decision='approved' then
    if p_public_object_path is null
       or p_public_object_path !~ ('^'||v_media.creator_id::text||'/'||v_media.product_id::text||'/[A-Za-z0-9._-]+$') then
      raise exception 'invalid published media path' using errcode='22023';
    end if;
    if not exists (
      select 1 from storage.objects
      where bucket_id='kp-product-media-staging' and name=v_media.staging_object_path
    ) then raise exception 'staging image missing' using errcode='P0002'; end if;
    if not exists (
      select 1 from storage.objects
      where bucket_id='kp-product-media' and name=p_public_object_path
    ) then raise exception 'published image missing; copy it before approval' using errcode='P0002'; end if;
    if not exists (
      select 1 from public.kp_products p join public.kp_creators c on c.id=p.creator_id
      where p.id=v_media.product_id and p.status='published' and c.status='active'
    ) then raise exception 'product and creator must be published and active' using errcode='55000'; end if;
  elsif p_public_object_path is not null then
    raise exception 'public path is only valid for approval' using errcode='22023';
  end if;

  update public.kp_product_media
  set status=p_decision,
      public_object_path=case when p_decision='approved' then p_public_object_path else null end,
      reviewed_by=v_actor, reviewed_at=now(),
      review_note=nullif(btrim(p_review_note),''),
      updated_at=now()
  where id=p_media_id;

  return jsonb_build_object('id',p_media_id,'status',p_decision);
end;
$$;

revoke all on function public.kp_review_product_media(uuid,text,text,text) from public, anon;
grant execute on function public.kp_review_product_media(uuid,text,text,text) to authenticated;
