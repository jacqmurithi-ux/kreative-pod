-- KREATIVE POD 2.0 — greenfield marketplace foundation
-- Apply only to an isolated development database after review. Never apply to the live club-shop project.
begin;

create extension if not exists pgcrypto;

create table if not exists public.kp_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.kp_creator_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null check (length(trim(display_name)) between 2 and 100),
  business_name text,
  category text not null,
  bio text not null check (length(trim(bio)) between 20 and 1200),
  public_link text,
  location text,
  status text not null default 'pending' check (status in ('pending','under_review','approved','rejected','withdrawn')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  review_note text
);
create unique index if not exists kp_creator_applications_one_per_user on public.kp_creator_applications(user_id);
create index if not exists kp_creator_applications_user_idx on public.kp_creator_applications(user_id, submitted_at desc);

create table if not exists public.kp_creators (
  id uuid primary key default gen_random_uuid(),
  display_name text not null,
  slug text not null unique,
  bio text not null default '',
  logo_path text,
  banner_path text,
  location text,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  created_at timestamptz not null default now()
);

create table if not exists public.kp_creator_memberships (
  creator_id uuid not null references public.kp_creators(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  membership_role text not null default 'owner' check (membership_role in ('owner','manager','fulfilment')),
  status text not null default 'active' check (status in ('active','revoked')),
  created_at timestamptz not null default now(),
  primary key (creator_id,user_id)
);

create table if not exists public.kp_marketplace_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  admin_role text not null check (admin_role in ('operations','finance','support','superadmin')),
  created_at timestamptz not null default now()
);

create table if not exists public.kp_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  active boolean not null default true
);

create table if not exists public.kp_products (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id),
  category_id uuid references public.kp_categories(id),
  title text not null check (length(trim(title)) between 2 and 160),
  slug text not null,
  description text not null default '',
  price_kes integer not null check (price_kes >= 0),
  currency text not null default 'KES' check (currency = 'KES'),
  status text not null default 'draft' check (status in ('draft','in_review','published','rejected','archived')),
  featured_image_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (creator_id,slug)
);
create index if not exists kp_products_public_idx on public.kp_products(status,created_at desc);

create table if not exists public.kp_product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete cascade,
  sku text,
  title text not null default 'Default',
  option_values jsonb not null default '{}'::jsonb check (jsonb_typeof(option_values)='object'),
  price_kes integer check (price_kes is null or price_kes >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (product_id,sku)
);

create table if not exists public.kp_variant_inventory (
  variant_id uuid primary key references public.kp_product_variants(id) on delete cascade,
  on_hand integer not null default 0 check (on_hand >= 0),
  reserved integer not null default 0 check (reserved >= 0 and reserved <= on_hand),
  updated_at timestamptz not null default now()
);

create table if not exists public.kp_orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  customer_user_id uuid references auth.users(id),
  guest_email text,
  guest_claim_hash text,
  currency text not null default 'KES' check (currency='KES'),
  subtotal_kes integer not null check (subtotal_kes >= 0),
  delivery_kes integer not null default 0 check (delivery_kes >= 0),
  total_kes integer not null check (total_kes = subtotal_kes + delivery_kes),
  status text not null default 'awaiting_payment' check (status in ('awaiting_payment','paid','processing','partially_fulfilled','fulfilled','cancelled','refunded','disputed')),
  created_at timestamptz not null default now()
);

create table if not exists public.kp_creator_orders (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id),
  status text not null default 'awaiting_payment' check (status in ('awaiting_payment','paid','in_production','ready','dispatched','collected','delivered','cancelled','returned','refunded')),
  production_completed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(order_id,creator_id)
);

create table if not exists public.kp_order_items (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id) on delete restrict,
  product_id uuid not null references public.kp_products(id),
  variant_id uuid not null references public.kp_product_variants(id),
  product_title_snapshot text not null,
  variant_snapshot jsonb not null default '{}'::jsonb,
  quantity integer not null check (quantity > 0),
  unit_price_kes integer not null check (unit_price_kes >= 0),
  line_total_kes integer not null check (line_total_kes = quantity * unit_price_kes)
);

create table if not exists public.kp_payment_attempts (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  provider text not null default 'paystack' check (provider='paystack'),
  provider_reference text not null unique,
  amount_kes integer not null check (amount_kes > 0),
  status text not null default 'initiated' check (status in ('initiated','pending','succeeded','failed','abandoned','reversed')),
  verified_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.kp_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null default 'paystack',
  event_key text not null unique,
  event_type text not null,
  payload jsonb not null,
  processed_at timestamptz,
  processing_error text,
  received_at timestamptz not null default now()
);

create table if not exists public.kp_financial_ledger (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id),
  creator_order_id uuid references public.kp_creator_orders(id),
  entry_type text not null check (entry_type in ('sale','commission','refund','adjustment','payout','reversal')),
  amount_kes bigint not null check (amount_kes <> 0),
  currency text not null default 'KES' check (currency='KES'),
  idempotency_key text not null unique,
  available_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.kp_payout_batches (
  id uuid primary key default gen_random_uuid(),
  period_start date not null,
  period_end date not null,
  scheduled_date date not null,
  status text not null default 'draft' check (status in ('draft','pending_approval','approved','processing','paid','failed','reconciled','cancelled')),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  check (period_end >= period_start)
);

create table if not exists public.kp_payout_items (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_payout_batches(id),
  creator_id uuid not null references public.kp_creators(id),
  amount_kes bigint not null check (amount_kes > 0),
  status text not null default 'pending' check (status in ('pending','held','processing','paid','failed','reconciled')),
  transfer_reference text unique,
  created_at timestamptz not null default now(),
  unique(batch_id,creator_id)
);

create table if not exists public.kp_fulfilment_events (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id),
  actor_user_id uuid references auth.users(id),
  event_type text not null,
  note text,
  evidence_path text,
  created_at timestamptz not null default now()
);

create table if not exists public.kp_reviews (
  id uuid primary key default gen_random_uuid(),
  order_item_id uuid not null unique references public.kp_order_items(id),
  customer_user_id uuid not null references auth.users(id),
  product_id uuid not null references public.kp_products(id),
  rating smallint not null check (rating between 1 and 5),
  review_text text not null default '',
  status text not null default 'published' check (status in ('published','hidden','flagged')),
  created_at timestamptz not null default now()
);

create table if not exists public.kp_donations (
  id uuid primary key default gen_random_uuid(),
  order_id uuid references public.kp_orders(id),
  donor_name text,
  amount_kes integer not null check (amount_kes > 0),
  status text not null default 'pending' check (status in ('pending','confirmed','failed','refunded')),
  created_at timestamptz not null default now()
);

create table if not exists public.kp_audit_events (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id),
  action text not null,
  entity_type text not null,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- Authorization helper: creator membership is derived from server-managed membership rows.
create or replace function public.kp_is_creator_member(target_creator uuid)
returns boolean language sql stable security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1 from public.kp_creator_memberships m
    where m.creator_id = target_creator
      and m.user_id = auth.uid()
      and m.status = 'active'
  );
$$;
revoke all on function public.kp_is_creator_member(uuid) from public;
grant execute on function public.kp_is_creator_member(uuid) to authenticated;

alter table public.kp_profiles enable row level security;
alter table public.kp_creator_applications enable row level security;
alter table public.kp_creators enable row level security;
alter table public.kp_creator_memberships enable row level security;
alter table public.kp_marketplace_admins enable row level security;
alter table public.kp_categories enable row level security;
alter table public.kp_products enable row level security;
alter table public.kp_product_variants enable row level security;
alter table public.kp_variant_inventory enable row level security;
alter table public.kp_orders enable row level security;
alter table public.kp_creator_orders enable row level security;
alter table public.kp_order_items enable row level security;
alter table public.kp_payment_attempts enable row level security;
alter table public.kp_webhook_events enable row level security;
alter table public.kp_financial_ledger enable row level security;
alter table public.kp_payout_batches enable row level security;
alter table public.kp_payout_items enable row level security;
alter table public.kp_fulfilment_events enable row level security;
alter table public.kp_reviews enable row level security;
alter table public.kp_donations enable row level security;
alter table public.kp_audit_events enable row level security;

create policy kp_profiles_select_own on public.kp_profiles for select to authenticated using (user_id=auth.uid());
create policy kp_profiles_insert_own on public.kp_profiles for insert to authenticated with check (user_id=auth.uid());
create policy kp_profiles_update_own on public.kp_profiles for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

create policy kp_applications_read_own on public.kp_creator_applications for select to authenticated using (user_id=auth.uid());
create policy kp_applications_submit_own on public.kp_creator_applications for insert to authenticated with check (user_id=auth.uid() and status='pending' and reviewed_by is null);
create policy kp_applications_update_own_pending on public.kp_creator_applications for update to authenticated using (user_id=auth.uid() and status in ('pending','under_review')) with check (user_id=auth.uid() and status in ('pending','under_review') and reviewed_by is null);

create policy kp_creators_public_active on public.kp_creators for select to anon, authenticated using (status='active');
create policy kp_creators_member_read on public.kp_creators for select to authenticated using (public.kp_is_creator_member(id));
create policy kp_membership_read_self on public.kp_creator_memberships for select to authenticated using (user_id=auth.uid());
create policy kp_admin_read_self on public.kp_marketplace_admins for select to authenticated using (user_id=auth.uid());
create policy kp_categories_public_active on public.kp_categories for select to anon,authenticated using (active);

create policy kp_products_public_published on public.kp_products for select to anon,authenticated using (status='published');
create policy kp_products_creator_read on public.kp_products for select to authenticated using (public.kp_is_creator_member(creator_id));
create policy kp_products_creator_insert on public.kp_products for insert to authenticated with check (public.kp_is_creator_member(creator_id) and status in ('draft','in_review'));
create policy kp_products_creator_update on public.kp_products for update to authenticated using (public.kp_is_creator_member(creator_id)) with check (public.kp_is_creator_member(creator_id) and status in ('draft','in_review','archived'));

create policy kp_variants_public_read on public.kp_product_variants for select to anon,authenticated using (active and exists(select 1 from public.kp_products p where p.id=product_id and p.status='published'));
create policy kp_variants_creator_read on public.kp_product_variants for select to authenticated using (exists(select 1 from public.kp_products p where p.id=product_id and public.kp_is_creator_member(p.creator_id)));
create policy kp_variants_creator_insert on public.kp_product_variants for insert to authenticated with check (exists(select 1 from public.kp_products p where p.id=product_id and public.kp_is_creator_member(p.creator_id) and p.status in ('draft','in_review')));
create policy kp_variants_creator_update on public.kp_product_variants for update to authenticated using (exists(select 1 from public.kp_products p where p.id=product_id and public.kp_is_creator_member(p.creator_id))) with check (exists(select 1 from public.kp_products p where p.id=product_id and public.kp_is_creator_member(p.creator_id)));

create policy kp_inventory_public_read on public.kp_variant_inventory for select to anon,authenticated using (exists(select 1 from public.kp_product_variants v join public.kp_products p on p.id=v.product_id where v.id=variant_id and v.active and p.status='published'));
create policy kp_inventory_creator_read on public.kp_variant_inventory for select to authenticated using (exists(select 1 from public.kp_product_variants v join public.kp_products p on p.id=v.product_id where v.id=variant_id and public.kp_is_creator_member(p.creator_id)));

create policy kp_orders_customer_read on public.kp_orders for select to authenticated using (customer_user_id=auth.uid());
create policy kp_creator_orders_creator_read on public.kp_creator_orders for select to authenticated using (public.kp_is_creator_member(creator_id));
create policy kp_creator_orders_customer_read on public.kp_creator_orders for select to authenticated using (exists(select 1 from public.kp_orders o where o.id=order_id and o.customer_user_id=auth.uid()));
create policy kp_order_items_creator_read on public.kp_order_items for select to authenticated using (exists(select 1 from public.kp_creator_orders co where co.id=creator_order_id and public.kp_is_creator_member(co.creator_id)));
create policy kp_order_items_customer_read on public.kp_order_items for select to authenticated using (exists(select 1 from public.kp_creator_orders co join public.kp_orders o on o.id=co.order_id where co.id=creator_order_id and o.customer_user_id=auth.uid()));
create policy kp_fulfilment_creator_read on public.kp_fulfilment_events for select to authenticated using (exists(select 1 from public.kp_creator_orders co where co.id=creator_order_id and public.kp_is_creator_member(co.creator_id)));
create policy kp_fulfilment_customer_read on public.kp_fulfilment_events for select to authenticated using (exists(select 1 from public.kp_creator_orders co join public.kp_orders o on o.id=co.order_id where co.id=creator_order_id and o.customer_user_id=auth.uid()));
create policy kp_ledger_creator_read on public.kp_financial_ledger for select to authenticated using (public.kp_is_creator_member(creator_id));
create policy kp_payout_items_creator_read on public.kp_payout_items for select to authenticated using (public.kp_is_creator_member(creator_id));
create policy kp_payout_batches_creator_read on public.kp_payout_batches for select to authenticated using (exists(select 1 from public.kp_payout_items pi where pi.batch_id=id and public.kp_is_creator_member(pi.creator_id)));
create policy kp_reviews_public_read on public.kp_reviews for select to anon,authenticated using (status='published');
create policy kp_reviews_customer_insert on public.kp_reviews for insert to authenticated with check (customer_user_id=auth.uid() and exists(select 1 from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id where oi.id=order_item_id and co.status in ('collected','delivered')));

-- Atomic variant reservation primitives. Only trusted server-side code may invoke these.
create or replace function public.kp_reserve_variant_stock(target_variant uuid, requested_quantity integer)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare changed integer;
begin
  if requested_quantity is null or requested_quantity < 1 or requested_quantity > 100 then
    raise exception 'Invalid quantity';
  end if;
  update public.kp_variant_inventory i
     set reserved = i.reserved + requested_quantity, updated_at = now()
   where i.variant_id = target_variant
     and i.on_hand - i.reserved >= requested_quantity
     and exists (
       select 1 from public.kp_product_variants v
       join public.kp_products p on p.id=v.product_id
       where v.id=i.variant_id and v.active and p.status='published'
     );
  get diagnostics changed = row_count;
  return changed = 1;
end;
$$;
create or replace function public.kp_release_variant_stock(target_variant uuid, requested_quantity integer)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare changed integer;
begin
  if requested_quantity is null or requested_quantity < 1 or requested_quantity > 100 then
    raise exception 'Invalid quantity';
  end if;
  update public.kp_variant_inventory
     set reserved = reserved - requested_quantity, updated_at = now()
   where variant_id=target_variant and reserved >= requested_quantity;
  get diagnostics changed = row_count;
  return changed = 1;
end;
$$;
revoke all on function public.kp_reserve_variant_stock(uuid,integer) from public, anon, authenticated;
revoke all on function public.kp_release_variant_stock(uuid,integer) from public, anon, authenticated;
grant execute on function public.kp_reserve_variant_stock(uuid,integer) to service_role;
grant execute on function public.kp_release_variant_stock(uuid,integer) to service_role;

-- No browser role can write payment, ledger, payout, webhook, donation, fulfilment or audit records.
-- Those writes are performed by narrowly scoped server-side functions after verification.
-- Minimal API grants; RLS remains the row-level authorization boundary.
grant usage on schema public to anon, authenticated;
grant select on public.kp_creators, public.kp_categories, public.kp_products,
  public.kp_product_variants, public.kp_variant_inventory, public.kp_reviews to anon, authenticated;
grant select, insert, update on public.kp_profiles to authenticated;
grant select, insert, update on public.kp_creator_applications to authenticated;
grant select on public.kp_creator_memberships, public.kp_marketplace_admins to authenticated;
grant select, insert, update on public.kp_products, public.kp_product_variants to authenticated;
grant select on public.kp_creator_orders, public.kp_order_items, public.kp_fulfilment_events, public.kp_financial_ledger, public.kp_payout_items, public.kp_payout_batches to authenticated;
grant select on public.kp_orders to authenticated;
grant insert on public.kp_reviews to authenticated;

-- Create the private profile row when Supabase Auth creates a user.
create or replace function public.kp_handle_new_user()
returns trigger language plpgsql security definer
set search_path = pg_catalog, public
as $$
begin
  insert into public.kp_profiles(user_id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name',''))
  on conflict (user_id) do nothing;
  return new;
end;
$$;
drop trigger if exists kp_on_auth_user_created on auth.users;
create trigger kp_on_auth_user_created after insert on auth.users
for each row execute function public.kp_handle_new_user();


-- Checkout RPCs: callable only by the trusted Edge Function service role.
create or replace function public.kp_create_checkout(
  p_items jsonb, p_email text, p_customer_user_id uuid default null, p_delivery_kes integer default 0
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_order uuid := gen_random_uuid();
  v_creator_order uuid;
  v_creator uuid;
  v_variant uuid;
  v_product uuid;
  v_qty integer;
  v_price integer;
  v_title text;
  v_variant_title text;
  v_options jsonb;
  v_subtotal integer := 0;
  v_total integer;
  v_ref text := 'KP2-' || upper(replace(gen_random_uuid()::text,'-',''));
  v_number text := 'KP-' || upper(substr(replace(v_order::text,'-',''),1,12));
  v_group record;
begin
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 20 then
    raise exception 'Cart must contain between 1 and 20 items';
  end if;
  if p_email is null or p_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' then
    raise exception 'A valid customer email is required';
  end if;
  if p_delivery_kes < 0 or p_delivery_kes > 100000 then raise exception 'Invalid delivery amount'; end if;

  -- Lock inventory in stable variant order to reduce deadlocks.
  for v_variant in
    select distinct (x->>'variant_id')::uuid from jsonb_array_elements(p_items) x order by 1
  loop
    perform 1 from public.kp_variant_inventory where variant_id=v_variant for update;
  end loop;

  for v_variant, v_qty in
    select (x->>'variant_id')::uuid, sum((x->>'quantity')::integer)::integer
    from jsonb_array_elements(p_items) x
    group by (x->>'variant_id')::uuid
  loop
    if v_qty < 1 or v_qty > 20 then raise exception 'Invalid item quantity'; end if;
    select p.id,p.creator_id,p.title,v.title,v.option_values,
           coalesce(v.price_kes,p.price_kes)
      into v_product,v_creator,v_title,v_variant_title,v_options,v_price
    from public.kp_product_variants v
    join public.kp_products p on p.id=v.product_id
    where v.id=v_variant and v.active and p.status='published';
    if not found then raise exception 'A cart item is no longer available'; end if;
    if v_price < 1 then raise exception 'Invalid product price'; end if;
    update public.kp_variant_inventory
      set reserved=reserved+v_qty,updated_at=now()
      where variant_id=v_variant and on_hand-reserved>=v_qty;
    if not found then raise exception 'Insufficient stock for %',v_title; end if;
    v_subtotal := v_subtotal + v_price*v_qty;
  end loop;

  v_total := v_subtotal + p_delivery_kes;
  insert into public.kp_orders(id,order_number,customer_user_id,guest_email,currency,subtotal_kes,delivery_kes,total_kes)
  values(v_order,v_number,p_customer_user_id,lower(p_email),'KES',v_subtotal,p_delivery_kes,v_total);

  for v_group in
    select distinct p.creator_id from jsonb_array_elements(p_items) x
    join public.kp_product_variants v on v.id=(x->>'variant_id')::uuid
    join public.kp_products p on p.id=v.product_id
  loop
    insert into public.kp_creator_orders(order_id,creator_id) values(v_order,v_group.creator_id)
    returning id into v_creator_order;
    for v_variant, v_qty in
      select (x->>'variant_id')::uuid,sum((x->>'quantity')::integer)::integer
      from jsonb_array_elements(p_items) x
      join public.kp_product_variants v on v.id=(x->>'variant_id')::uuid
      join public.kp_products p on p.id=v.product_id
      where p.creator_id=v_group.creator_id
      group by (x->>'variant_id')::uuid
    loop
      select p.id,p.title,v.title,v.option_values,coalesce(v.price_kes,p.price_kes)
        into v_product,v_title,v_variant_title,v_options,v_price
      from public.kp_product_variants v join public.kp_products p on p.id=v.product_id
      where v.id=v_variant;
      insert into public.kp_order_items(creator_order_id,product_id,variant_id,product_title_snapshot,variant_snapshot,quantity,unit_price_kes,line_total_kes)
      values(v_creator_order,v_product,v_variant,v_title,jsonb_build_object('title',v_variant_title,'options',v_options),v_qty,v_price,v_qty*v_price);
    end loop;
  end loop;

  insert into public.kp_payment_attempts(order_id,provider_reference,amount_kes,status)
  values(v_order,v_ref,v_total,'initiated');
  return jsonb_build_object('order_id',v_order,'order_number',v_number,'reference',v_ref,'amount_kes',v_total,'currency','KES','email',lower(p_email));
end;
$$;

create or replace function public.kp_finalize_paystack_payment(p_reference text,p_payload jsonb)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_attempt public.kp_payment_attempts%rowtype;
  v_expected integer;
  v_updated integer;
begin
  select * into v_attempt from public.kp_payment_attempts
  where provider_reference=p_reference for update;
  if not found then return false; end if;
  if v_attempt.status='succeeded' then return true; end if;
  if v_attempt.status not in ('initiated','pending') then return false; end if;

  update public.kp_payment_attempts set status='succeeded',verified_at=now()
  where id=v_attempt.id;
  update public.kp_orders set status='paid' where id=v_attempt.order_id and status='awaiting_payment';
  update public.kp_creator_orders set status='paid' where order_id=v_attempt.order_id and status='awaiting_payment';

  select count(distinct oi.variant_id) into v_expected
  from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id;
  update public.kp_variant_inventory i
    set on_hand=i.on_hand-oi.quantity,reserved=i.reserved-oi.quantity,updated_at=now()
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id and i.variant_id=oi.variant_id
    and i.reserved>=oi.quantity and i.on_hand>=oi.quantity;
  get diagnostics v_updated = row_count;
  if v_updated <> v_expected then raise exception 'Reserved inventory mismatch while finalizing paid order'; end if;

  insert into public.kp_webhook_events(event_key,event_type,payload,processed_at)
  values('paystack:'||p_reference,'charge.success',p_payload,now())
  on conflict(event_key) do update set processed_at=excluded.processed_at,payload=excluded.payload;
  return true;
end;
$$;

revoke all on function public.kp_create_checkout(jsonb,text,uuid,integer) from public,anon,authenticated;
revoke all on function public.kp_finalize_paystack_payment(text,jsonb) from public,anon,authenticated;
grant execute on function public.kp_create_checkout(jsonb,text,uuid,integer) to service_role;
grant execute on function public.kp_finalize_paystack_payment(text,jsonb) to service_role;


create or replace function public.kp_cancel_unpaid_checkout(p_reference text)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_order uuid;
begin
  select order_id into v_order from public.kp_payment_attempts
   where provider_reference=p_reference and status in ('initiated','pending') for update;
  if not found then return false; end if;
  update public.kp_payment_attempts set status='abandoned' where provider_reference=p_reference and status in ('initiated','pending');
  update public.kp_orders set status='cancelled' where id=v_order and status='awaiting_payment';
  update public.kp_creator_orders set status='cancelled' where order_id=v_order and status='awaiting_payment';
  update public.kp_variant_inventory i
    set reserved=i.reserved-oi.quantity,updated_at=now()
  from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_order and i.variant_id=oi.variant_id and i.reserved>=oi.quantity;
  return true;
end;
$$;
revoke all on function public.kp_cancel_unpaid_checkout(text) from public,anon,authenticated;
grant execute on function public.kp_cancel_unpaid_checkout(text) to service_role;

commit;
 then
    raise exception 'A valid customer email is required';
  end if;
  if p_delivery_kes < 0 or p_delivery_kes > 100000 then raise exception 'Invalid delivery amount'; end if;

  -- Lock inventory in stable variant order to reduce deadlocks.
  for v_variant in
    select distinct (x->>'variant_id')::uuid from jsonb_array_elements(p_items) x order by 1
  loop
    perform 1 from public.kp_variant_inventory where variant_id=v_variant for update;
  end loop;

  for v_variant, v_qty in
    select (x->>'variant_id')::uuid, sum((x->>'quantity')::integer)::integer
    from jsonb_array_elements(p_items) x
    group by (x->>'variant_id')::uuid
  loop
    if v_qty < 1 or v_qty > 20 then raise exception 'Invalid item quantity'; end if;
    select p.id,p.creator_id,p.title,v.title,v.option_values,
           coalesce(v.price_kes,p.price_kes)
      into v_product,v_creator,v_title,v_variant_title,v_options,v_price
    from public.kp_product_variants v
    join public.kp_products p on p.id=v.product_id
    where v.id=v_variant and v.active and p.status='published';
    if not found then raise exception 'A cart item is no longer available'; end if;
    if v_price < 1 then raise exception 'Invalid product price'; end if;
    update public.kp_variant_inventory
      set reserved=reserved+v_qty,updated_at=now()
      where variant_id=v_variant and on_hand-reserved>=v_qty;
    if not found then raise exception 'Insufficient stock for %',v_title; end if;
    v_subtotal := v_subtotal + v_price*v_qty;
  end loop;

  v_total := v_subtotal + p_delivery_kes;
  insert into public.kp_orders(id,order_number,customer_user_id,guest_email,currency,subtotal_kes,delivery_kes,total_kes)
  values(v_order,v_number,p_customer_user_id,lower(p_email),'KES',v_subtotal,p_delivery_kes,v_total);

  for v_group in
    select distinct p.creator_id from jsonb_array_elements(p_items) x
    join public.kp_product_variants v on v.id=(x->>'variant_id')::uuid
    join public.kp_products p on p.id=v.product_id
  loop
    insert into public.kp_creator_orders(order_id,creator_id) values(v_order,v_group.creator_id)
    returning id into v_creator_order;
    for v_variant, v_qty in
      select (x->>'variant_id')::uuid,sum((x->>'quantity')::integer)::integer
      from jsonb_array_elements(p_items) x
      join public.kp_product_variants v on v.id=(x->>'variant_id')::uuid
      join public.kp_products p on p.id=v.product_id
      where p.creator_id=v_group.creator_id
      group by (x->>'variant_id')::uuid
    loop
      select p.id,p.title,v.title,v.option_values,coalesce(v.price_kes,p.price_kes)
        into v_product,v_title,v_variant_title,v_options,v_price
      from public.kp_product_variants v join public.kp_products p on p.id=v.product_id
      where v.id=v_variant;
      insert into public.kp_order_items(creator_order_id,product_id,variant_id,product_title_snapshot,variant_snapshot,quantity,unit_price_kes,line_total_kes)
      values(v_creator_order,v_product,v_variant,v_title,jsonb_build_object('title',v_variant_title,'options',v_options),v_qty,v_price,v_qty*v_price);
    end loop;
  end loop;

  insert into public.kp_payment_attempts(order_id,provider_reference,amount_kes,status)
  values(v_order,v_ref,v_total,'initiated');
  return jsonb_build_object('order_id',v_order,'order_number',v_number,'reference',v_ref,'amount_kes',v_total,'currency','KES','email',lower(p_email));
end;
$$;

create or replace function public.kp_finalize_paystack_payment(p_reference text,p_payload jsonb)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_attempt public.kp_payment_attempts%rowtype;
  v_expected integer;
  v_updated integer;
begin
  select * into v_attempt from public.kp_payment_attempts
  where provider_reference=p_reference for update;
  if not found then return false; end if;
  if v_attempt.status='succeeded' then return true; end if;
  if v_attempt.status not in ('initiated','pending') then return false; end if;

  update public.kp_payment_attempts set status='succeeded',verified_at=now()
  where id=v_attempt.id;
  update public.kp_orders set status='paid' where id=v_attempt.order_id and status='awaiting_payment';
  update public.kp_creator_orders set status='paid' where order_id=v_attempt.order_id and status='awaiting_payment';

  select count(distinct oi.variant_id) into v_expected
  from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id;
  update public.kp_variant_inventory i
    set on_hand=i.on_hand-oi.quantity,reserved=i.reserved-oi.quantity,updated_at=now()
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_attempt.order_id and i.variant_id=oi.variant_id
    and i.reserved>=oi.quantity and i.on_hand>=oi.quantity;
  get diagnostics v_updated = row_count;
  if v_updated <> v_expected then raise exception 'Reserved inventory mismatch while finalizing paid order'; end if;

  insert into public.kp_webhook_events(event_key,event_type,payload,processed_at)
  values('paystack:'||p_reference,'charge.success',p_payload,now())
  on conflict(event_key) do update set processed_at=excluded.processed_at,payload=excluded.payload;
  return true;
end;
$$;

revoke all on function public.kp_create_checkout(jsonb,text,uuid,integer) from public,anon,authenticated;
revoke all on function public.kp_finalize_paystack_payment(text,jsonb) from public,anon,authenticated;
grant execute on function public.kp_create_checkout(jsonb,text,uuid,integer) to service_role;
grant execute on function public.kp_finalize_paystack_payment(text,jsonb) to service_role;


create or replace function public.kp_cancel_unpaid_checkout(p_reference text)
returns boolean language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_order uuid;
begin
  select order_id into v_order from public.kp_payment_attempts
   where provider_reference=p_reference and status in ('initiated','pending') for update;
  if not found then return false; end if;
  update public.kp_payment_attempts set status='abandoned' where provider_reference=p_reference and status in ('initiated','pending');
  update public.kp_orders set status='cancelled' where id=v_order and status='awaiting_payment';
  update public.kp_creator_orders set status='cancelled' where order_id=v_order and status='awaiting_payment';
  update public.kp_variant_inventory i
    set reserved=i.reserved-oi.quantity,updated_at=now()
  from public.kp_order_items oi join public.kp_creator_orders co on co.id=oi.creator_order_id
  where co.order_id=v_order and i.variant_id=oi.variant_id and i.reserved>=oi.quantity;
  return true;
end;
$$;
revoke all on function public.kp_cancel_unpaid_checkout(text) from public,anon,authenticated;
grant execute on function public.kp_cancel_unpaid_checkout(text) to service_role;

commit;
