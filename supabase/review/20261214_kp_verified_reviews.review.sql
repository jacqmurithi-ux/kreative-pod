-- KREATIVE POD verified reviews and privacy-safe public projections.
-- REVIEW ONLY. Apply after foundation, operations kernel and event guards.
-- No production database changes are made by this file.
begin;

-- Use wall-clock event times rather than transaction-start timestamps so
-- multiple clearance changes inside one transaction retain deterministic order.
alter table public.kp_delivery_clearance_events
  alter column created_at set default clock_timestamp();

-- Newly submitted reviews wait for trusted moderation before becoming public.
alter table public.kp_product_reviews
  drop constraint if exists kp_product_reviews_moderation_state_check;
alter table public.kp_product_reviews
  add constraint kp_product_reviews_moderation_state_check
  check (moderation_state in ('pending','visible','hidden','flagged'));

alter table public.kp_product_reviews
  add column if not exists moderated_by uuid references auth.users(id) on delete restrict,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_reason text;

create index if not exists kp_reviews_pending_idx
  on public.kp_product_reviews(created_at) where moderation_state='pending';

-- Submit one review for one exact purchased order line.
-- The caller's verified Auth user ID is passed only by the trusted Edge Function.
create or replace function private.kp_submit_verified_product_review(
  p_actor_user_id uuid,
  p_order_item_id uuid,
  p_rating smallint,
  p_review_title text default null,
  p_review_body text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_item public.kp_order_items%rowtype;
  v_creator_order public.kp_creator_orders%rowtype;
  v_order public.kp_orders%rowtype;
  v_review_id uuid;
  v_title text;
  v_body text;
  v_confirmation_type text;
begin
  if p_actor_user_id is null or p_order_item_id is null
     or p_rating is null or p_rating not between 1 and 5 then
    raise exception 'valid customer, order line and rating are required' using errcode='22023';
  end if;

  v_title := nullif(btrim(regexp_replace(coalesce(p_review_title,''), '<[^>]*>', '', 'g')), '');
  v_body := nullif(btrim(regexp_replace(coalesce(p_review_body,''), '<[^>]*>', '', 'g')), '');
  if length(coalesce(v_title,'')) > 120 or length(coalesce(v_body,'')) > 2000 then
    raise exception 'review text is too long' using errcode='22023';
  end if;
  if v_title is null and v_body is null then
    raise exception 'write a short review before submitting' using errcode='22023';
  end if;

  select * into v_item
  from public.kp_order_items
  where id=p_order_item_id
  for share;
  if not found then
    raise exception 'eligible purchase line not found' using errcode='P0002';
  end if;

  select * into v_creator_order
  from public.kp_creator_orders
  where id=v_item.creator_order_id
  for share;
  if not found then
    raise exception 'creator order not found' using errcode='P0002';
  end if;

  select * into v_order
  from public.kp_orders
  where id=v_creator_order.order_id
  for share;
  if not found or v_order.customer_user_id is distinct from p_actor_user_id then
    raise exception 'only the purchasing customer can review this item' using errcode='42501';
  end if;

  if v_order.payment_state <> 'verified'
     or not exists (
       select 1
       from public.kp_payments p
       join public.kp_payment_state_events pse on pse.payment_id=p.id
       where p.order_id=v_order.id and pse.state='verified'
     ) then
    raise exception 'verified payment is required' using errcode='55000';
  end if;

  if v_creator_order.status='delivered' then
    v_confirmation_type := 'delivery';
  elsif v_creator_order.status='collected' then
    v_confirmation_type := 'collection';
  else
    raise exception 'delivery or collection must be confirmed first' using errcode='55000';
  end if;

  if not exists (
    select 1 from public.kp_delivery_confirmations dc
    where dc.creator_order_id=v_creator_order.id
      and dc.confirmation_type=v_confirmation_type
      and dc.confirmed_at is not null
      and dc.refund_dispute_clear=true
      and dc.reconciliation_clear=true
  ) then
    raise exception 'confirmed delivery or collection clearance is required' using errcode='55000';
  end if;

  if exists (
    select 1
    from public.kp_delivery_clearance_events e
    where e.creator_order_id=v_creator_order.id
      and e.clearance_type in ('refund_dispute','reconciliation')
      and e.cleared=false
      and e.id = (
        select e2.id
        from public.kp_delivery_clearance_events e2
        where e2.creator_order_id=e.creator_order_id
          and e2.clearance_type=e.clearance_type
        order by e2.created_at desc,e2.id desc
        limit 1
      )
  ) then
    raise exception 'an active refund, dispute or reconciliation hold blocks review eligibility' using errcode='55000';
  end if;

  -- Prevent creators, managers and fulfilment members from reviewing their own catalogue.
  if exists (
    select 1 from public.kp_creator_members m
    where m.creator_id=v_item.creator_id and m.user_id=p_actor_user_id
  ) then
    raise exception 'creator team members cannot review their own products' using errcode='42501';
  end if;

  insert into public.kp_product_reviews(
    product_id,order_item_id,customer_user_id,rating,review_title,review_body,
    moderation_state,verified_purchase
  ) values (
    v_item.product_id,v_item.id,p_actor_user_id,p_rating,v_title,v_body,
    'pending',true
  ) returning id into v_review_id;

  return jsonb_build_object(
    'review_id',v_review_id,
    'moderation_state','pending',
    'verified_purchase',true,
    'message','Your verified review has been submitted for moderation.'
  );
exception
  when unique_violation then
    raise exception 'this purchase line already has a review' using errcode='23505';
end;
$$;

revoke all on function private.kp_submit_verified_product_review(uuid,uuid,smallint,text,text)
  from public,anon,authenticated;
grant execute on function private.kp_submit_verified_product_review(uuid,uuid,smallint,text,text)
  to service_role;

-- Moderation is a separate trusted operation. Review text and purchase identity
-- remain immutable after submission; only visibility metadata can change.
create or replace function private.kp_moderate_product_review(
  p_actor_user_id uuid,
  p_review_id uuid,
  p_state text,
  p_reason text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_review public.kp_product_reviews%rowtype;
  v_role text;
begin
  if p_actor_user_id is null or p_review_id is null
     or p_state not in ('visible','hidden','flagged') then
    raise exception 'invalid moderation request' using errcode='22023';
  end if;

  select role into v_role
  from public.kp_marketplace_admins
  where user_id=p_actor_user_id and active=true;

  if v_role is null or v_role not in ('moderator','operations','superadmin') then
    raise exception 'marketplace moderation permission required' using errcode='42501';
  end if;

  update public.kp_product_reviews
  set moderation_state=p_state,
      moderated_by=p_actor_user_id,
      moderated_at=now(),
      moderation_reason=nullif(btrim(p_reason),''),
      updated_at=now()
  where id=p_review_id
  returning * into v_review;

  if not found then
    raise exception 'review not found' using errcode='P0002';
  end if;

  return jsonb_build_object('review_id',v_review.id,'moderation_state',v_review.moderation_state);
end;
$$;

revoke all on function private.kp_moderate_product_review(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function private.kp_moderate_product_review(uuid,uuid,text,text)
  to service_role;


-- Public PostgREST wrappers are service-role only; caller identity is supplied
-- only after the Edge Function validates the caller's JWT with Supabase Auth.
create or replace function public.kp_submit_verified_product_review(
  p_actor_user_id uuid,p_order_item_id uuid,p_rating smallint,
  p_review_title text default null,p_review_body text default null
) returns jsonb
language sql security definer set search_path=''
as $kp_review$
  select private.kp_submit_verified_product_review(
    p_actor_user_id,p_order_item_id,p_rating,p_review_title,p_review_body
  );
$kp_review$;
revoke all on function public.kp_submit_verified_product_review(uuid,uuid,smallint,text,text)
  from public,anon,authenticated;
grant execute on function public.kp_submit_verified_product_review(uuid,uuid,smallint,text,text)
  to service_role;

create or replace function public.kp_moderate_product_review(
  p_actor_user_id uuid,p_review_id uuid,p_state text,p_reason text default null
) returns jsonb
language sql security definer set search_path=''
as $kp_review$
  select private.kp_moderate_product_review(p_actor_user_id,p_review_id,p_state,p_reason);
$kp_review$;
revoke all on function public.kp_moderate_product_review(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function public.kp_moderate_product_review(uuid,uuid,text,text)
  to service_role;

-- Protect the purchase identity and review content against direct mutation.
create or replace function private.kp_guard_product_review_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op='DELETE' then
    raise exception 'reviews are retained; use moderation state instead' using errcode='55000';
  end if;
  if new.id is distinct from old.id
     or new.product_id is distinct from old.product_id
     or new.order_item_id is distinct from old.order_item_id
     or new.customer_user_id is distinct from old.customer_user_id
     or new.rating is distinct from old.rating
     or new.review_title is distinct from old.review_title
     or new.review_body is distinct from old.review_body
     or new.verified_purchase is distinct from old.verified_purchase
     or new.created_at is distinct from old.created_at then
    raise exception 'review content and purchase identity are immutable' using errcode='55000';
  end if;
  return new;
end;
$$;
revoke all on function private.kp_guard_product_review_mutation() from public,anon,authenticated;
drop trigger if exists kp_product_reviews_guard_mutation on public.kp_product_reviews;
create trigger kp_product_reviews_guard_mutation
before update or delete on public.kp_product_reviews
for each row execute function private.kp_guard_product_review_mutation();

-- Public projection contains no Auth UUID, email, order ID or customer-supplied identity.
create or replace view public.kp_product_reviews_public
with (security_barrier=true) as
select
  r.product_id,
  r.rating,
  r.review_title,
  r.review_body,
  'Verified buyer'::text as reviewer_label,
  r.created_at
from public.kp_product_reviews r
where r.moderation_state='visible'
  and r.verified_purchase=true;

-- The aggregate exposes only counts and averages from visible verified reviews.
create or replace view public.kp_product_rating_summary
with (security_barrier=true) as
select p.id as product_id,
  count(r.id)::integer as rating_count,
  round(avg(r.rating)::numeric,2) as average_rating,
  count(r.id) filter (where r.rating=5)::integer as five_star_count
from public.kp_products p
left join public.kp_product_reviews r
  on r.product_id=p.id
 and r.moderation_state='visible'
 and r.verified_purchase=true
group by p.id;

revoke all on public.kp_product_reviews_public,public.kp_product_rating_summary from public,anon,authenticated;
grant select on public.kp_product_reviews_public,public.kp_product_rating_summary to anon,authenticated;

commit;
