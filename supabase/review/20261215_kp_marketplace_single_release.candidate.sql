-- KREATIVE POD — SINGLE MARKETPLACE RELEASE CANDIDATE
-- REVIEW ONLY: NOT APPROVED, NOT DEPLOYED, DO NOT EXECUTE IN PRODUCTION.
-- Generated from the ordered component sources below. This exact artifact is
-- the candidate to validate on PostgreSQL 16 and 17.11 before any approval.
-- Scope: kp_* marketplace objects and explicitly named private.kp_* objects only.
-- Existing Timau Union FC club-shop objects, Auth configuration and Paystack
-- secrets/settings are outside scope and must remain unchanged.

begin;


-- ============================================================================
-- Foundation and hardening
-- Source: docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql
-- ============================================================================

-- KREATIVE POD — CONSOLIDATED FOUNDATION REVIEW CANDIDATE
-- Status: NOT APPROVED / NOT VALIDATED / DO NOT EXECUTE.
-- Target: dedicated kp_* marketplace namespace in the Timau Union FC Supabase project.
-- This file consolidates the former foundation + hardening drafts in dependency order.
-- No production SQL has been executed. This file is a review artifact only.
--
-- Release blockers remain: no PostgreSQL parser/test execution; no server-side
-- checkout/payment/webhook/fulfilment/ledger/payout/review procedures; no public
-- catalogue or privacy-safe review projection; no customer-safe order projection;
-- no storage policy; no trusted provisioning workflow; no complete role/grant audit.
-- Do not treat successful static inspection as migration validation.
--
-- Existing club shop objects are explicitly out of scope. All privilege changes
-- below name kp_* relations only. Do not add schema-wide grants/revokes.
--

-- Data API exposure; private schema grants; trusted admin provisioning procedure.

create schema if not exists private;

-- Creator membership is the sole creator authorization source.
create table if not exists public.kp_creators (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  display_name text not null,
  bio text,
  status text not null default 'pending' check (status in ('pending','active','suspended','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.kp_creator_members (
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  membership_role text not null default 'owner' check (membership_role in ('owner','manager','fulfilment')),
  status text not null default 'active' check (status in ('invited','active','suspended')),
  created_at timestamptz not null default now(),
  primary key (creator_id, user_id)
);
create index if not exists kp_creator_members_user_idx on public.kp_creator_members(user_id, status);

-- Marketplace-wide administrator membership is provisioned only by a trusted
-- operator; there is deliberately no self-service INSERT policy.
create table if not exists public.kp_marketplace_admins (
  user_id uuid primary key references auth.users(id) on delete restrict,
  role text not null check (role in ('operations','finance','moderator','superadmin')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.kp_categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.kp_categories(id) on delete restrict,
  name text not null,
  slug text not null unique,
  active boolean not null default true,
  sort_order integer not null default 0
);

create table if not exists public.kp_products (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  category_id uuid references public.kp_categories(id) on delete set null,
  title text not null,
  slug text not null,
  description text,
  price_kes bigint not null check (price_kes >= 0),
  currency text not null default 'KES' check (currency = 'KES'),
  status text not null default 'draft' check (status in ('draft','pending_review','published','rejected','archived')),
  condition text check (condition in ('new','used','made_to_order')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (creator_id, slug),
  unique (id, creator_id)
);
create index if not exists kp_products_discovery_idx on public.kp_products(status, category_id, price_kes, created_at desc);
create index if not exists kp_products_creator_idx on public.kp_products(creator_id, status);

create table if not exists public.kp_inventory (
  product_id uuid primary key references public.kp_products(id) on delete restrict,
  quantity_on_hand integer not null default 0 check (quantity_on_hand >= 0),
  quantity_reserved integer not null default 0 check (quantity_reserved >= 0 and quantity_reserved <= quantity_on_hand),
  updated_at timestamptz not null default now()
);
create table if not exists public.kp_inventory_events (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete restrict,
  event_type text not null check (event_type in ('opening','restock','reserve','release','sale','adjustment','return')),
  quantity_delta integer not null,
  reference_type text,
  reference_id uuid,
  actor_user_id uuid references auth.users(id),
  reason text,
  created_at timestamptz not null default now()
);

create table if not exists public.kp_orders (
  id uuid primary key default gen_random_uuid(),
  customer_user_id uuid references auth.users(id) on delete restrict,
  customer_email text,
  order_number text not null unique,
  currency text not null default 'KES' check (currency = 'KES'),
  total_kes bigint not null check (total_kes >= 0),
  payment_state text not null default 'pending' check (payment_state in ('pending','verified','failed','refunded','disputed')),
  created_at timestamptz not null default now()
);
create table if not exists public.kp_creator_orders (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  status text not null default 'awaiting_payment' check (status in ('awaiting_payment','processing','ready','dispatched','delivered','collected','cancelled','exception')),
  created_at timestamptz not null default now(),
  unique (order_id, creator_id),
  unique (id, creator_id)
);
create table if not exists public.kp_order_items (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null,
  creator_id uuid not null,
  product_id uuid not null,
  product_title_snapshot text not null,
  sku_snapshot text,
  unit_price_kes bigint not null check (unit_price_kes >= 0),
  quantity integer not null check (quantity > 0),
  commission_bps_snapshot integer not null check (commission_bps_snapshot between 0 and 10000),
  created_at timestamptz not null default now(),
  foreign key (creator_order_id, creator_id) references public.kp_creator_orders(id, creator_id) on delete restrict,
  foreign key (product_id, creator_id) references public.kp_products(id, creator_id) on delete restrict,
  unique (id, creator_id)
);

create table if not exists public.kp_fulfilment_events (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id) on delete restrict,
  event_type text not null check (event_type in ('processing','ready','dispatched','delivery_confirmed','collection_confirmed','failed_delivery','returned','cancelled')),
  actor_user_id uuid references auth.users(id),
  confirmation_source text check (confirmation_source in ('customer','courier_evidence','operations')),
  evidence_reference text,
  reason text,
  occurred_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (id, creator_order_id)
);

create table if not exists public.kp_payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  provider text not null,
  provider_reference text not null unique,
  amount_kes bigint not null check (amount_kes >= 0),
  currency text not null check (currency = 'KES'),
  verified_at timestamptz,
  state text not null check (state in ('pending','verified','failed','refunded','disputed')),
  created_at timestamptz not null default now()
);
create table if not exists public.kp_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  provider_event_id text not null,
  payload_hash text not null,
  processed_at timestamptz,
  outcome text,
  created_at timestamptz not null default now(),
  unique (provider, provider_event_id)
);

create table if not exists public.kp_commission_rules (
  id uuid primary key default gen_random_uuid(),
  version integer not null unique,
  rate_bps integer not null check (rate_bps between 0 and 10000),
  active_from timestamptz not null,
  active_until timestamptz,
  created_at timestamptz not null default now(),
  check (active_until is null or active_until > active_from)
);

create table if not exists public.kp_creator_ledger (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  order_item_id uuid references public.kp_order_items(id) on delete restrict,
  entry_type text not null check (entry_type in ('sale_pending','sale_available','commission','gateway_fee','refund','adjustment','payout')),
  amount_kes bigint not null,
  eligibility_state text not null default 'pending' check (eligibility_state in ('pending','held','available','allocated','paid','reversed')),
  eligible_at timestamptz,
  idempotency_key text not null unique,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists kp_creator_ledger_creator_idx on public.kp_creator_ledger(creator_id, created_at desc, eligibility_state);

create table if not exists public.kp_payout_batches (
  id uuid primary key default gen_random_uuid(),
  payout_date date not null,
  cutoff_at timestamptz not null,
  state text not null default 'draft' check (state in ('draft','approved','processing','paid','failed','cancelled')),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.kp_payout_items (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_payout_batches(id) on delete restrict,
  ledger_entry_id uuid not null unique references public.kp_creator_ledger(id) on delete restrict,
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  amount_kes bigint not null check (amount_kes > 0),
  created_at timestamptz not null default now()
);
create table if not exists public.kp_payout_transfers (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_payout_batches(id) on delete restrict,
  provider_reference text unique,
  state text not null check (state in ('queued','submitted','succeeded','failed','reconciled')),
  reconciled_at timestamptz,
  created_at timestamptz not null default now()
);

-- Product ratings are one per verified delivered/collected purchase line.
-- Rating submission must be server-validated against the signed-in customer/order.
create table if not exists public.kp_product_reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.kp_products(id) on delete restrict,
  order_item_id uuid not null unique references public.kp_order_items(id) on delete restrict,
  customer_user_id uuid not null references auth.users(id) on delete restrict,
  rating smallint not null check (rating between 1 and 5),
  review_title text,
  review_body text,
  moderation_state text not null default 'visible' check (moderation_state in ('visible','hidden','flagged')),
  verified_purchase boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists kp_reviews_product_idx on public.kp_product_reviews(product_id, moderation_state, created_at desc);

-- Immutable status history; delivery/collection confirmation must be evidence-backed.
create table if not exists public.kp_delivery_confirmations (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id) on delete restrict,
  confirmation_type text not null check (confirmation_type in ('delivery','collection')),
  confirmed_by uuid references auth.users(id),
  confirmation_source text not null check (confirmation_source in ('customer','courier_evidence','operations')),
  evidence_reference text,
  confirmed_at timestamptz not null,
  refund_dispute_clear boolean not null default false,
  reconciliation_clear boolean not null default false,
  created_at timestamptz not null default now(),
  unique (creator_order_id, confirmation_type)
);

-- Trusted membership predicates. Functions live in non-exposed private schema.
create or replace function private.kp_is_creator_member(p_creator_id uuid)
returns boolean language sql stable security definer
set search_path = '' as $$
  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id = p_creator_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
  );
$$;
create or replace function private.kp_is_marketplace_admin()
returns boolean language sql stable security definer
set search_path = '' as $$
  select exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id = (select auth.uid()) and a.active
  );
$$;
revoke all on function private.kp_is_creator_member(uuid) from public, anon;
revoke all on function private.kp_is_marketplace_admin() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.kp_is_creator_member(uuid) to authenticated;
grant execute on function private.kp_is_marketplace_admin() to authenticated;

-- Enable RLS across every marketplace table.
do $$
declare t text;
begin
  foreach t in array array[
    'kp_creators','kp_creator_members','kp_marketplace_admins','kp_categories',
    'kp_products','kp_inventory','kp_inventory_events','kp_orders','kp_creator_orders',
    'kp_order_items','kp_fulfilment_events','kp_payments','kp_webhook_events',
    'kp_commission_rules','kp_creator_ledger','kp_payout_batches','kp_payout_items',
    'kp_payout_transfers','kp_product_reviews','kp_delivery_confirmations'
  ] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- No anonymous table access is granted here. Public catalogue/review access should
-- be exposed only through a reviewed security_invoker view or server endpoint.
grant select, insert, update, delete on public.kp_creators, public.kp_creator_members,
  public.kp_products, public.kp_inventory, public.kp_product_reviews to authenticated;
grant select on public.kp_categories to authenticated;
grant select on public.kp_orders, public.kp_creator_orders, public.kp_order_items,
  public.kp_fulfilment_events, public.kp_creator_ledger, public.kp_payout_batches,
  public.kp_payout_items, public.kp_payout_transfers to authenticated;

create policy kp_creator_self_read on public.kp_creators for select to authenticated
using (private.kp_is_creator_member(id) or private.kp_is_marketplace_admin());
create policy kp_creator_member_read on public.kp_creator_members for select to authenticated
using (user_id = (select auth.uid()) or private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_products_creator_read on public.kp_products for select to authenticated
using (
  private.kp_is_creator_member(creator_id)
  or (
    status = 'published'
    and exists (
      select 1 from public.kp_creators c
      where c.id = creator_id and c.status = 'active'
    )
  )
  or private.kp_is_marketplace_admin()
);
create policy kp_products_creator_insert on public.kp_products for insert to authenticated
with check (private.kp_is_creator_member(creator_id) and status in ('draft','pending_review'));
create policy kp_products_creator_update on public.kp_products for update to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin())
with check (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_categories_read on public.kp_categories for select to authenticated using (active or private.kp_is_marketplace_admin());
create policy kp_inventory_creator_read on public.kp_inventory for select to authenticated
using (exists(select 1 from public.kp_products p where p.id = product_id and private.kp_is_creator_member(p.creator_id)) or private.kp_is_marketplace_admin());
create policy kp_inventory_events_creator_read on public.kp_inventory_events for select to authenticated
using (exists(select 1 from public.kp_products p where p.id = product_id and private.kp_is_creator_member(p.creator_id)) or private.kp_is_marketplace_admin());
create policy kp_creator_orders_read on public.kp_creator_orders for select to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_order_items_read on public.kp_order_items for select to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_fulfilment_events_read on public.kp_fulfilment_events for select to authenticated
using (exists(select 1 from public.kp_creator_orders co where co.id = creator_order_id and private.kp_is_creator_member(co.creator_id)) or private.kp_is_marketplace_admin());
create policy kp_ledger_read on public.kp_creator_ledger for select to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_payout_items_read on public.kp_payout_items for select to authenticated
using (private.kp_is_creator_member(creator_id) or private.kp_is_marketplace_admin());
create policy kp_product_reviews_read on public.kp_product_reviews for select to authenticated
using (moderation_state = 'visible' or customer_user_id = (select auth.uid()) or private.kp_is_marketplace_admin());
-- No direct client review INSERT policy is created here. Review submission must
-- be implemented through a guarded server-side operation that verifies customer
-- ownership, verified payment, delivery/collection, clearance flags and no
-- creator self-rating. See the hardening addendum and discovery test plan.
create policy kp_delivery_confirmation_creator_read on public.kp_delivery_confirmations for select to authenticated
using (exists(select 1 from public.kp_creator_orders co where co.id = creator_order_id and private.kp_is_creator_member(co.creator_id)) or private.kp_is_marketplace_admin());

-- No creator policies on payments, webhooks, commission rules, payout batches,
-- transfers, admin membership, parent orders or delivery-confirmation writes.
-- RLS therefore denies direct client writes/reads unless a later reviewed policy
-- explicitly grants a narrow use case. Do not add broad authenticated policies.

-- Eligibility is derived from an immutable delivery/collection confirmation and
-- clearance flags. Server-side ledger posting must be transactional/idempotent.
create or replace view public.kp_creator_earnings_summary
with (security_invoker = true) as
select l.creator_id,
  coalesce(sum(l.amount_kes) filter (where l.eligibility_state = 'pending'),0)::bigint as pending_kes,
  coalesce(sum(l.amount_kes) filter (where l.eligibility_state = 'available'),0)::bigint as available_kes,
  coalesce(sum(l.amount_kes) filter (where l.eligibility_state = 'allocated'),0)::bigint as allocated_kes,
  coalesce(sum(l.amount_kes) filter (where l.eligibility_state = 'paid'),0)::bigint as paid_kes
from public.kp_creator_ledger l
group by l.creator_id;

-- Rating aggregates: only visible, verified-purchase reviews.
create or replace view public.kp_product_rating_summary
with (security_invoker = true) as
select p.id as product_id,
  count(r.id)::integer as rating_count,
  round(avg(r.rating)::numeric, 2) as average_rating,
  count(r.id) filter (where r.rating = 5)::integer as five_star_count
from public.kp_products p
left join public.kp_product_reviews r
  on r.product_id = p.id and r.moderation_state = 'visible' and r.verified_purchase
group by p.id;
-- IMPORTANT REVIEW GAPS BEFORE THIS CAN BE A REAL MIGRATION:
-- 1. Add explicit server-only RPC/Edge Functions for payment verification,
--    inventory reservation/sale, delivery confirmation, ledger posting and payouts.
-- 2. Add immutable UPDATE/DELETE blockers for ledger, payment, webhook, event and
--    review purchase identity fields; enforce review edit ownership/time window.
-- 3. Design customer own-order access and safe public catalogue projection.
-- 4. Add trusted admin provisioning and creator membership invitation workflows.
-- 5. Validate policy recursion/definer-function grants, FK/index coverage and all
--    grants against the project's actual schema exposure and roles.
-- 6. Implement payout eligibility transition transactionally; this view is only
--    a balance summary, not the authorization or posting mechanism.
-- 7. Add product image/storage policies and moderation/reporting workflows.

-- ===== HARDENING LAYER (formerly first-kp-marketplace-hardening-addendum.sql) =====
-- Remove the broad table grants in the first draft. RLS is not a substitute
-- for SQL privileges. Start from no direct access and grant only the minimum.
-- Scope every privilege change strictly to kp_ objects. Never use schema-wide
-- REVOKE/GRANT statements here: public/private also contain live club-shop
-- objects and helpers that this marketplace draft must not affect.
revoke all privileges on
  public.kp_creators, public.kp_creator_members, public.kp_marketplace_admins,
  public.kp_categories, public.kp_products, public.kp_inventory,
  public.kp_inventory_events, public.kp_orders, public.kp_creator_orders,
  public.kp_order_items, public.kp_fulfilment_events, public.kp_payments,
  public.kp_webhook_events, public.kp_commission_rules, public.kp_creator_ledger,
  public.kp_payout_batches, public.kp_payout_items, public.kp_payout_transfers,
  public.kp_product_reviews, public.kp_delivery_confirmations
from anon, authenticated;

-- Re-grant only the helper functions needed by KREATIVE POD RLS policies.
grant usage on schema private to authenticated;
revoke all on function private.kp_is_creator_member(uuid) from public, anon;
revoke all on function private.kp_is_marketplace_admin() from public, anon;
grant execute on function private.kp_is_creator_member(uuid) to authenticated;
grant execute on function private.kp_is_marketplace_admin() to authenticated;

-- Read access needed by creator workspace. RLS policies from the base draft
-- remain the row-level boundary. Do not grant raw customer parent orders,
-- payment/webhook rows, admin memberships, commission rules or payout transfers.
grant select on public.kp_creators, public.kp_creator_members,
  public.kp_products, public.kp_categories, public.kp_inventory,
  public.kp_inventory_events, public.kp_creator_orders, public.kp_order_items,
  public.kp_fulfilment_events, public.kp_creator_ledger,
  public.kp_payout_items, public.kp_product_reviews,
  public.kp_delivery_confirmations to authenticated;

-- Creator product creation is limited to drafts awaiting moderation.
grant insert (creator_id, category_id, title, slug, description, price_kes, currency, condition)
  on public.kp_products to authenticated;
grant update (category_id, title, slug, description, price_kes, condition)
  on public.kp_products to authenticated;

-- Product creator ownership and publication state cannot be changed by browser DML.
drop policy if exists kp_products_creator_insert on public.kp_products;
drop policy if exists kp_products_creator_update on public.kp_products;
create policy kp_products_creator_insert on public.kp_products
for insert to authenticated
with check (
  private.kp_is_creator_member(creator_id)
  and status = 'draft'
  and currency = 'KES'
);
create policy kp_products_creator_update on public.kp_products
for update to authenticated
using (
  private.kp_is_creator_member(creator_id)
  and status in ('draft','rejected')
)
with check (
  private.kp_is_creator_member(creator_id)
  and status in ('draft','rejected')
  and currency = 'KES'
);

-- Remove direct review submission. A narrowly scoped server-side procedure
-- must validate payment, ownership, delivery/collection and creator self-rating.
drop policy if exists kp_product_reviews_insert on public.kp_product_reviews;
revoke insert, update, delete on public.kp_product_reviews from authenticated;

-- Membership and marketplace-admin provisioning are trusted server/operator
-- actions only. No creator can add another member or elevate their own role.
revoke insert, update, delete on public.kp_creator_members,
  public.kp_marketplace_admins from authenticated;

-- A product must never be reassigned to another creator through any future
-- privileged client path. Server-side ownership transfer, if ever supported,
-- requires a separate audited workflow.
create or replace function private.kp_reject_creator_reassignment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.creator_id is distinct from old.creator_id then
    raise exception 'creator ownership is immutable' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function private.kp_reject_creator_reassignment() from public, anon, authenticated;
drop trigger if exists kp_products_creator_immutable on public.kp_products;
create trigger kp_products_creator_immutable
before update of creator_id on public.kp_products
for each row execute function private.kp_reject_creator_reassignment();

-- Append-only records: all corrections must be represented by compensating
-- entries/events, not edits or deletes. This is defense in depth even for
-- trusted service paths; privileged database owners can still bypass triggers.
create or replace function private.kp_reject_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'record is append-only; create a compensating record' using errcode = '55000';
end;
$$;
revoke all on function private.kp_reject_mutation() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array[
    'kp_inventory_events','kp_fulfilment_events','kp_payments',
    'kp_webhook_events','kp_creator_ledger','kp_payout_items',
    'kp_delivery_confirmations'
  ] loop
    execute format('drop trigger if exists %I on public.%I', t || '_immutable', t);
    execute format(
      'create trigger %I before update or delete on public.%I for each row execute function private.kp_reject_mutation()',
      t || '_immutable', t
    );
  end loop;
end $$;

-- Prevent creator sub-order items from being changed after order creation.
-- This draft uses append-only order lines; cancellation/refunds are represented
-- through order/ledger events in the eventual server-side workflow.
drop trigger if exists kp_order_items_immutable on public.kp_order_items;
create trigger kp_order_items_immutable
before update or delete on public.kp_order_items
for each row execute function private.kp_reject_mutation();

-- Parent orders, creator sub-orders and inventory quantities have no direct
-- authenticated DML grants. All writes must be implemented as server-only,
-- transactional functions with explicit actor authorization and audit events.

-- Reviews are readable only when visible, or by their customer, or moderator/admin.
-- No direct client mutation privileges are granted by this addendum.
revoke insert, update, delete on public.kp_products, public.kp_inventory,
  public.kp_inventory_events, public.kp_orders, public.kp_creator_orders,
  public.kp_order_items, public.kp_fulfilment_events, public.kp_payments,
  public.kp_webhook_events, public.kp_commission_rules, public.kp_creator_ledger,
  public.kp_payout_batches, public.kp_payout_items, public.kp_payout_transfers,
  public.kp_delivery_confirmations from authenticated;

-- ===== ADDITIONAL PRIVACY GUARDS IDENTIFIED DURING CONSOLIDATION =====
-- Creator membership rows must not reveal other members' Auth UUIDs to peers.
drop policy if exists kp_creator_member_read on public.kp_creator_members;
create policy kp_creator_member_read on public.kp_creator_members
for select to authenticated
using (user_id = (select auth.uid()) or private.kp_is_marketplace_admin());

-- Raw review rows contain customer_user_id and order_item_id. Do not expose
-- them directly to authenticated clients. A later privacy-safe projection or
-- narrowly scoped server endpoint must expose only approved public review fields.
revoke select on public.kp_product_reviews from authenticated;

-- Keep the rating summary view ungranted until a reviewed public-safe projection
-- is implemented. security_invoker alone does not remove private columns from
-- a directly granted base table.
revoke all on public.kp_product_rating_summary from anon, authenticated;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.


-- ============================================================================
-- Stage 1 onboarding and trusted provisioning
-- Source: docs/review-drafts/kp-marketplace-stage1-onboarding-migration-addendum.review.sql
-- ============================================================================

-- KREATIVE POD — STAGE 1 FOUNDATION ADDENDUM
-- Status: REVIEW ONLY / NOT VALIDATED / DO NOT EXECUTE IN PRODUCTION.
-- Apply order for isolated testing only:
--   1) kp-marketplace-foundation-consolidated.review.sql
--   2) this addendum
-- This file depends on the base kp_* tables and private helper schema.
-- It does not alter shop_* tables, club-shop, Auth users, donations or Paystack.

-- Checkout idempotency: request scope and canonical request hash are opaque hashes.
create table if not exists public.kp_checkout_idempotency (
  id uuid primary key default gen_random_uuid(),
  scope_sha256 text not null check (scope_sha256 ~ '^[0-9a-f]{64}$'),
  idempotency_key text not null,
  request_sha256 text not null check (request_sha256 ~ '^[0-9a-f]{64}$'),
  order_id uuid references public.kp_orders(id) on delete restrict,
  state text not null default 'started' check (state in ('started','completed','failed')),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (scope_sha256, idempotency_key),
  check ((state = 'completed' and order_id is not null and completed_at is not null) or state <> 'completed')
);
create index if not exists kp_checkout_idempotency_order_idx
  on public.kp_checkout_idempotency(order_id) where order_id is not null;

create table if not exists public.kp_inventory_reservations (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.kp_orders(id) on delete restrict,
  product_id uuid not null references public.kp_products(id) on delete restrict,
  quantity integer not null check (quantity > 0),
  state text not null default 'held' check (state in ('held','committed','released','expired')),
  expires_at timestamptz not null,
  committed_at timestamptz,
  released_at timestamptz,
  created_at timestamptz not null default now(),
  unique (order_id, product_id),
  check ((state = 'committed' and committed_at is not null) or state <> 'committed')
);
create index if not exists kp_inventory_reservations_expiry_idx
  on public.kp_inventory_reservations(state, expires_at);

-- Outbox stores opaque aggregate IDs, not customer contact or provider payloads.
create table if not exists public.kp_marketplace_outbox (
  id uuid primary key default gen_random_uuid(),
  dedupe_key text not null unique,
  event_type text not null,
  aggregate_type text not null,
  aggregate_id uuid not null,
  state text not null default 'pending' check (state in ('pending','processing','delivered','failed')),
  attempts integer not null default 0 check (attempts >= 0),
  available_at timestamptz not null default now(),
  delivered_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists kp_marketplace_outbox_pending_idx
  on public.kp_marketplace_outbox(available_at, created_at) where state in ('pending','failed');

-- Trusted creator ownership evidence. Evidence references must point to protected
-- records and must not contain identity documents, PII or secrets themselves.
create table if not exists public.kp_creator_verifications (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  verification_status text not null check (verification_status in ('verified','rejected','superseded')),
  verification_method text not null,
  evidence_reference text not null,
  verified_by uuid not null references auth.users(id) on delete restrict,
  verified_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index if not exists kp_creator_verifications_creator_idx
  on public.kp_creator_verifications(creator_id, verified_at desc);

create table if not exists public.kp_creator_provisioning_events (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.kp_creators(id) on delete restrict,
  target_user_id uuid references auth.users(id) on delete restrict,
  verification_id uuid references public.kp_creator_verifications(id) on delete restrict,
  event_type text not null check (event_type in ('creator_owner_provisioned','creator_activated','creator_suspended','creator_reinstated')),
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  reason text not null,
  occurred_at timestamptz not null default now()
);
create index if not exists kp_creator_provisioning_events_creator_idx
  on public.kp_creator_provisioning_events(creator_id, occurred_at desc);

-- Migration batches are auditable attempts against a fixed source snapshot.
create table if not exists public.kp_migration_batches (
  id uuid primary key default gen_random_uuid(),
  source_system text not null check (source_system in ('timau_union_fc_shop')),
  source_snapshot_at timestamptz not null,
  dry_run boolean not null default true,
  state text not null default 'planned'
    check (state in ('planned','running','validated','committed','failed','rolled_back')),
  source_manifest jsonb not null default '{}'::jsonb,
  reconciliation_summary jsonb not null default '{}'::jsonb,
  started_at timestamptz,
  completed_at timestamptz,
  created_by uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  check ((state in ('planned','running') and completed_at is null)
      or state in ('validated','committed','failed','rolled_back'))
);
create index if not exists kp_migration_batches_source_idx
  on public.kp_migration_batches(source_system, created_at desc);

-- A source row can map to multiple target entities (e.g. shop_orders to both
-- kp_orders and kp_creator_orders). Text source IDs support different legacy PK types.
create table if not exists public.kp_source_record_map (
  id uuid primary key default gen_random_uuid(),
  source_system text not null check (source_system in ('timau_union_fc_shop')),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  target_entity text not null check (target_entity in (
    'kp_products','kp_inventory','kp_orders','kp_creator_orders','kp_order_items',
    'kp_payments','kp_inventory_events','kp_fulfilment_events'
  )),
  target_record_id uuid not null,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  source_updated_at timestamptz,
  imported_at timestamptz not null default now(),
  unique (source_system, source_entity, source_record_id, target_entity),
  unique (target_entity, target_record_id)
);
create index if not exists kp_source_record_map_batch_idx
  on public.kp_source_record_map(batch_id, source_entity);

-- Store sanitized diagnostics only. Never copy customer PII or provider payloads here.
create table if not exists public.kp_migration_row_results (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_entity text not null,
  source_record_id text not null,
  outcome text not null check (outcome in ('preview_insert','inserted','already_mapped','conflict','skipped','error')),
  target_entity text,
  target_record_id uuid,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  issue_code text,
  sanitized_details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (batch_id, source_entity, source_record_id)
);
create index if not exists kp_migration_row_results_batch_idx
  on public.kp_migration_row_results(batch_id, outcome);

-- Creator owner provisioning requires an active marketplace superadmin. The
-- function verifies the target Auth UUID exists, but the operator must attest
-- that it is the correct account and has independently verified club authority.
create or replace function private.kp_provision_creator_owner(
  p_slug text, p_display_name text, p_owner_user_id uuid,
  p_verification_method text, p_evidence_reference text, p_reason text
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_creator_id uuid;
  v_verification_id uuid;
  v_actor uuid := auth.uid();
begin
  if v_actor is null or not exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id = v_actor and a.active and a.role = 'superadmin'
  ) then
    raise exception 'marketplace superadmin authorization required' using errcode = '42501';
  end if;
  if nullif(btrim(p_slug), '') is null
     or nullif(btrim(p_display_name), '') is null
     or nullif(btrim(p_verification_method), '') is null
     or nullif(btrim(p_evidence_reference), '') is null
     or nullif(btrim(p_reason), '') is null then
    raise exception 'creator identity, evidence and reason are required' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_owner_user_id) then
    raise exception 'owner must be an existing Auth account' using errcode = '22023';
  end if;
  if exists (select 1 from public.kp_creators c where c.slug = p_slug) then
    raise exception 'creator slug already exists' using errcode = '23505';
  end if;
  insert into public.kp_creators(slug, display_name, status)
  values (p_slug, p_display_name, 'pending') returning id into v_creator_id;
  insert into public.kp_creator_verifications(
    creator_id, verification_status, verification_method, evidence_reference, verified_by
  ) values (
    v_creator_id, 'verified', p_verification_method, p_evidence_reference, v_actor
  ) returning id into v_verification_id;
  insert into public.kp_creator_members(creator_id, user_id, membership_role, status)
  values (v_creator_id, p_owner_user_id, 'owner', 'active');
  insert into public.kp_creator_provisioning_events(
    creator_id, target_user_id, verification_id, event_type, actor_user_id, reason
  ) values (
    v_creator_id, p_owner_user_id, v_verification_id,
    'creator_owner_provisioned', v_actor, p_reason
  );
  return v_creator_id;
end;
$$;

create or replace function private.kp_activate_verified_creator(
  p_creator_id uuid, p_reason text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare v_actor uuid := auth.uid();
begin
  if v_actor is null or not exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id = v_actor and a.active and a.role = 'superadmin'
  ) then
    raise exception 'marketplace superadmin authorization required' using errcode = '42501';
  end if;
  if nullif(btrim(p_reason), '') is null then
    raise exception 'activation reason is required' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.kp_creator_verifications v
    where v.creator_id = p_creator_id and v.verification_status = 'verified'
  ) or not exists (
    select 1 from public.kp_creator_members m
    where m.creator_id = p_creator_id and m.membership_role = 'owner' and m.status = 'active'
  ) then
    raise exception 'verified creator ownership is required before activation' using errcode = '23514';
  end if;
  update public.kp_creators set status = 'active', updated_at = now()
  where id = p_creator_id and status = 'pending';
  if not found then
    raise exception 'creator is missing or not pending' using errcode = '23514';
  end if;
  insert into public.kp_creator_provisioning_events(
    creator_id, event_type, actor_user_id, reason
  ) values (p_creator_id, 'creator_activated', v_actor, p_reason);
end;
$$;

revoke all on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) from public, anon;
revoke all on function private.kp_activate_verified_creator(uuid,text) from public, anon;
grant execute on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) to authenticated;
grant execute on function private.kp_activate_verified_creator(uuid,text) to authenticated;

-- Keep all operational records inaccessible to browser roles. RLS is defense
-- in depth; no anon/authenticated table privileges are granted by this addendum.
alter table public.kp_checkout_idempotency enable row level security;
alter table public.kp_inventory_reservations enable row level security;
alter table public.kp_marketplace_outbox enable row level security;
alter table public.kp_creator_verifications enable row level security;
alter table public.kp_creator_provisioning_events enable row level security;
alter table public.kp_migration_batches enable row level security;
alter table public.kp_source_record_map enable row level security;
alter table public.kp_migration_row_results enable row level security;

revoke all privileges on
  public.kp_checkout_idempotency, public.kp_inventory_reservations,
  public.kp_marketplace_outbox, public.kp_creator_verifications,
  public.kp_creator_provisioning_events, public.kp_migration_batches,
  public.kp_source_record_map, public.kp_migration_row_results
from anon, authenticated;

create or replace function private.kp_stage1_reject_mutation()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'record is append-only; create a compensating record' using errcode = '55000';
end;
$$;
revoke all on function private.kp_stage1_reject_mutation() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array[
    'kp_creator_verifications','kp_creator_provisioning_events',
    'kp_source_record_map','kp_migration_row_results'
  ] loop
    execute format('drop trigger if exists %I on public.%I', t || '_immutable', t);
    execute format(
      'create trigger %I before update or delete on public.%I for each row execute function private.kp_stage1_reject_mutation()',
      t || '_immutable', t
    );
  end loop;
end $$;

-- Migration batch state changes, checkout coordination, reservations and outbox
-- are server-worker responsibilities. No public/authenticated table policies exist.

-- END: review-only addendum. Transactional checkout/payment/fulfilment/ledger
-- procedures, import worker, safe projections, admin bootstrap and tests remain.


-- ============================================================================
-- Legacy shop archive and source protection
-- Source: supabase/review/20261215_kp_legacy_shop_archive_import.review.sql
-- ============================================================================

-- KREATIVE POD legacy shop archive/import stage (review artifact).
-- NOT A PRODUCTION MIGRATION. Depends on the foundation + Stage 1 addendum.
-- This stage preserves every source column as canonical JSONB before any
-- transformation. It intentionally does NOT create marketplace sales/earnings.
-- A later typed materializer must map the archive into kp_* and reconcile it.

create schema if not exists private;

create table if not exists private.kp_legacy_shop_archive (
  source_system text not null check (source_system = 'timau_union_fc_shop'),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  source_payload jsonb not null,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  source_created_at timestamptz,
  source_updated_at timestamptz,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  archived_at timestamptz not null default clock_timestamp(),
  primary key (source_system, source_entity, source_record_id, batch_id)
);

create index if not exists kp_legacy_shop_archive_batch_idx
  on private.kp_legacy_shop_archive(batch_id, source_entity);
create index if not exists kp_legacy_shop_archive_payload_gin
  on private.kp_legacy_shop_archive using gin(source_payload jsonb_path_ops);

revoke all on private.kp_legacy_shop_archive from public, anon, authenticated;
grant select, insert on private.kp_legacy_shop_archive to service_role;

drop trigger if exists kp_legacy_shop_archive_immutable on private.kp_legacy_shop_archive;
create trigger kp_legacy_shop_archive_immutable
before update or delete on private.kp_legacy_shop_archive
for each row execute function private.kp_stage1_reject_mutation();

create or replace function private.kp_capture_legacy_shop_snapshot(
  p_batch_id uuid,
  p_dry_run boolean default true
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_entity text;
  v_table text;
  v_row record;
  v_payload jsonb;
  v_id text;
  v_hash text;
  v_existing_hash text;
  v_count bigint;
  v_inserted bigint;
  v_existing bigint;
  v_conflicts bigint;
  v_orphans bigint;
  v_order_kes numeric;
  v_line_kes numeric;
  v_payment_kes numeric;
  v_payment_success_kes numeric;
  v_payment_other_kes numeric;
  v_stock_mismatch_count bigint;
  v_duplicate_source_maps bigint;
  v_duplicate_target_maps bigint;
  v_stock_report jsonb := '[]'::jsonb;
  v_report jsonb := '{}'::jsonb;
  v_entities text[] := array[
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  ];
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-shop:' || p_batch_id::text, 0));
  if not exists (
    select 1 from public.kp_migration_batches b
    where b.id = p_batch_id
      and b.source_system = 'timau_union_fc_shop'
      and (b.state in ('planned','running') or (b.state='validated' and p_dry_run))
  ) then
    raise exception 'valid planned/running Timau shop migration batch required'
      using errcode = '22023';
  end if;

  -- Block concurrent writes to the six legacy source tables while the snapshot
  -- is read/captured. SHARE locks allow readers but prevent concurrent DML.
  lock table public.shop_products, public.shop_orders, public.shop_order_items,
    public.shop_payments, public.shop_stock_movements, public.shop_fulfillment_events
    in share mode;

  foreach v_entity in array v_entities loop
    v_table := v_entity;
    v_count := 0; v_inserted := 0; v_existing := 0;
    v_conflicts := 0; v_orphans := 0;
    v_order_kes := 0; v_line_kes := 0; v_payment_kes := 0;
    v_payment_success_kes := 0; v_payment_other_kes := 0;

    for v_row in execute format(
      'select to_jsonb(s) as payload from public.%I s order by s.id',
      v_table
    ) loop
      v_payload := v_row.payload;
      v_id := v_payload ->> 'id';
      if v_id is null then
        raise exception 'source row without id in %', v_entity using errcode = '23502';
      end if;

      v_hash := encode(
        extensions.digest(convert_to(v_payload::text, 'UTF8'), 'sha256'),
        'hex'
      );
      v_count := v_count + 1;
      if v_entity = 'shop_orders' then
        v_order_kes := v_order_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
      elsif v_entity = 'shop_order_items' then
        v_line_kes := v_line_kes + coalesce(nullif(v_payload ->> 'line_total_kes','')::numeric,0)
          + coalesce(nullif(v_payload ->> 'customization_fee_kes','')::numeric,0);
      elsif v_entity = 'shop_payments' then
        v_payment_kes := v_payment_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        if lower(coalesce(v_payload ->> 'status',''))='success' then
          v_payment_success_kes := v_payment_success_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        else
          v_payment_other_kes := v_payment_other_kes + coalesce(nullif(v_payload ->> 'amount_kes','')::numeric,0);
        end if;
      end if;

      select a.source_payload_sha256 into v_existing_hash
      from private.kp_legacy_shop_archive a
      where a.source_system = 'timau_union_fc_shop'
        and a.source_entity = v_entity
        and a.source_record_id = v_id
        and a.batch_id = p_batch_id;

      if found then
        if v_existing_hash = v_hash then
          v_existing := v_existing + 1;
        else
          v_conflicts := v_conflicts + 1;
        end if;
      elsif not p_dry_run then
        insert into private.kp_legacy_shop_archive(
          source_system, source_entity, source_record_id, source_payload,
          source_payload_sha256, source_created_at, source_updated_at, batch_id
        ) values (
          'timau_union_fc_shop', v_entity, v_id, v_payload, v_hash,
          nullif(v_payload ->> 'created_at','')::timestamptz,
          nullif(v_payload ->> 'updated_at','')::timestamptz,
          p_batch_id
        );
        v_inserted := v_inserted + 1;
      end if;

      -- Detect broken source references without guessing replacements.
      if v_entity = 'shop_order_items' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_order_items' and not exists (
        select 1 from public.shop_products p where p.id::text = v_payload ->> 'product_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_payments' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_stock_movements' and not exists (
        select 1 from public.shop_products p where p.id::text = v_payload ->> 'product_id'
      ) then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_stock_movements'
        and nullif(v_payload ->> 'order_id','') is not null
        and not exists (select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id')
      then v_orphans := v_orphans + 1; end if;
      if v_entity = 'shop_fulfillment_events' and not exists (
        select 1 from public.shop_orders o where o.id::text = v_payload ->> 'order_id'
      ) then v_orphans := v_orphans + 1; end if;
    end loop;

    v_report := v_report || jsonb_build_object(v_entity, jsonb_build_object(
      'source_rows', v_count,
      'archived_now', v_inserted,
      'already_archived_unchanged', v_existing,
      'payload_conflicts', v_conflicts,
      'orphaned_references', v_orphans,
      'reconciliation', jsonb_build_object(
        'order_amount_kes', v_order_kes,
        'line_total_plus_customization_kes', v_line_kes,
        'payment_attempts_amount_kes', v_payment_kes,
        'successful_payment_amount_kes', v_payment_success_kes,
        'non_success_payment_attempts_amount_kes', v_payment_other_kes
      )
    ));
  end loop;

  select count(*) into v_stock_mismatch_count
  from public.shop_products p
  where p.stock_quantity <> coalesce((
    select sum(m.quantity_change)::bigint
    from public.shop_stock_movements m where m.product_id = p.id
  ), 0);

  select coalesce(jsonb_agg(jsonb_build_object(
    'product_id',r.product_id,
    'product_name',r.product_name,
    'stock_quantity',r.stock_quantity,
    'movement_delta',r.movement_delta,
    'difference',r.stock_quantity-r.movement_delta
  ) order by r.product_id),'[]'::jsonb)
  into v_stock_report
  from (
    select p.id::text as product_id,p.name as product_name,p.stock_quantity,
      coalesce(sum(m.quantity_change),0)::bigint as movement_delta
    from public.shop_products p
    left join public.shop_stock_movements m on m.product_id=p.id
    group by p.id,p.name,p.stock_quantity
  ) r;

  select count(*) into v_duplicate_source_maps
  from (
    select source_system, source_entity, source_record_id, target_entity
    from public.kp_source_record_map
    group by source_system, source_entity, source_record_id, target_entity
    having count(*) > 1
  ) d;

  select count(*) into v_duplicate_target_maps
  from (
    select target_entity, target_record_id
    from public.kp_source_record_map
    group by target_entity, target_record_id
    having count(*) > 1
  ) d;

  if exists (
    select 1 from jsonb_each(v_report) e
    where coalesce((e.value ->> 'payload_conflicts')::bigint,0) > 0
       or coalesce((e.value ->> 'orphaned_references')::bigint,0) > 0
  ) or v_stock_mismatch_count > 0 or v_duplicate_source_maps > 0 or v_duplicate_target_maps > 0 then
    if p_dry_run then
      return jsonb_build_object(
        'batch_id', p_batch_id, 'dry_run', true,
        'status', 'blocked', 'entities', v_report,
        'stock_mismatch_products', v_stock_mismatch_count,
        'per_product_stock_reconciliation', v_stock_report,
        'duplicate_source_mappings', v_duplicate_source_maps,
        'duplicate_target_mappings', v_duplicate_target_maps
      );
    end if;
    -- Raising aborts the function statement and rolls back every archive insert
    -- from this invocation. A failed import cannot leave a partial snapshot.
    raise exception 'legacy archive blocked by payload conflicts or orphaned references'
      using errcode = '23514';
  end if;

  return jsonb_build_object(
    'batch_id', p_batch_id, 'dry_run', p_dry_run,
    'status', case when p_dry_run then 'preview_only' else 'archive_captured' end,
    'entities', v_report,
    'stock_mismatch_products', v_stock_mismatch_count,
    'per_product_stock_reconciliation', v_stock_report,
    'duplicate_source_mappings', v_duplicate_source_maps,
    'duplicate_target_mappings', v_duplicate_target_maps
  );
end;
$$;

revoke all on function private.kp_capture_legacy_shop_snapshot(uuid,boolean)
  from public, anon, authenticated;
grant execute on function private.kp_capture_legacy_shop_snapshot(uuid,boolean)
  to service_role;

-- Important scope: this is a lossless, idempotent private source archive stage.
-- It is not the typed kp_* materializer and does not establish cutover readiness.


-- ============================================================================
-- Checkout, payment, inventory and ledger operations
-- Source: supabase/review/20261214_kp_operations_kernel.review.sql
-- ============================================================================

-- KREATIVE POD — OPERATIONS KERNEL (REVIEW ONLY)
-- Depends on:
--   1) kp-marketplace-foundation-consolidated.review.sql
--   2) kp-marketplace-stage1-onboarding-migration-addendum.review.sql
-- NOT VALIDATED. DO NOT APPLY TO PRODUCTION.
-- This layer keeps payment and ledger history append-only. Mutable status columns
-- in the foundation are treated as compatibility snapshots, never the source of truth.

create table if not exists public.kp_payment_state_events (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.kp_payments(id) on delete restrict,
  provider_event_id text not null,
  state text not null check (state in ('initialized','verified','failed','refunded','disputed')),
  amount_kes bigint not null check (amount_kes >= 0),
  currency text not null check (currency = 'KES'),
  provider_reference text not null,
  provider_verified_at timestamptz,
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  unique (provider_event_id),
  unique (payment_id, provider_event_id)
);
alter table public.kp_payment_state_events
  add column if not exists event_sequence bigint generated by default as identity;
create unique index if not exists kp_payment_state_event_sequence_uidx
  on public.kp_payment_state_events(event_sequence);
create index if not exists kp_payment_state_events_latest_idx
  on public.kp_payment_state_events(payment_id, event_sequence desc);

create table if not exists public.kp_ledger_state_events (
  id uuid primary key default gen_random_uuid(),
  ledger_entry_id uuid not null references public.kp_creator_ledger(id) on delete restrict,
  state text not null check (state in ('pending','held','available','allocated','paid','reversed')),
  reason_code text not null,
  reference_id uuid,
  actor_user_id uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index if not exists kp_ledger_state_events_latest_idx
  on public.kp_ledger_state_events(ledger_entry_id, created_at desc);

create table if not exists public.kp_delivery_clearance_events (
  id uuid primary key default gen_random_uuid(),
  creator_order_id uuid not null references public.kp_creator_orders(id) on delete restrict,
  clearance_type text not null check (clearance_type in ('refund_dispute','reconciliation')),
  cleared boolean not null,
  reason text not null,
  actor_user_id uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index if not exists kp_delivery_clearance_latest_idx
  on public.kp_delivery_clearance_events(creator_order_id, clearance_type, created_at desc);

create table if not exists public.kp_payment_webhook_receipts (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider = 'paystack'),
  provider_event_id text not null unique,
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  received_at timestamptz not null default now()
);

alter table public.kp_payment_state_events enable row level security;
alter table public.kp_ledger_state_events enable row level security;
alter table public.kp_delivery_clearance_events enable row level security;
alter table public.kp_payment_webhook_receipts enable row level security;
revoke all privileges on public.kp_payment_state_events, public.kp_ledger_state_events,
  public.kp_delivery_clearance_events, public.kp_payment_webhook_receipts
from anon, authenticated;

create or replace function private.kp_create_checkout(
  p_items jsonb,
  p_customer_user_id uuid,
  p_customer_email text,
  p_scope_sha256 text,
  p_idempotency_key text,
  p_request_sha256 text
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_order_id uuid;
  v_order_number text;
  v_payment_reference text;
  v_total bigint := 0;
  v_rate integer;
  v_creator record;
  v_item record;
  v_product public.kp_products%rowtype;
  v_inventory public.kp_inventory%rowtype;
  v_creator_order_id uuid;
  v_existing public.kp_checkout_idempotency%rowtype;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 50 then
    raise exception 'invalid checkout items' using errcode = '22023';
  end if;
  if p_scope_sha256 !~ '^[0-9a-f]{64}$' or p_request_sha256 !~ '^[0-9a-f]{64}$'
     or nullif(btrim(p_idempotency_key), '') is null
     or length(p_idempotency_key) > 200 then
    raise exception 'invalid idempotency metadata' using errcode = '22023';
  end if;
  if p_customer_email is null or p_customer_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'valid customer email required' using errcode = '22023';
  end if;

  insert into public.kp_checkout_idempotency(scope_sha256,idempotency_key,request_sha256)
  values (p_scope_sha256,p_idempotency_key,p_request_sha256)
  on conflict (scope_sha256,idempotency_key) do nothing;
  select * into strict v_existing from public.kp_checkout_idempotency
  where scope_sha256=p_scope_sha256 and idempotency_key=p_idempotency_key for update;
  if v_existing.request_sha256 <> p_request_sha256 then
    raise exception 'idempotency key reused with different request' using errcode = '22023';
  end if;
  if v_existing.state = 'completed' then
    return jsonb_build_object('order_id',v_existing.order_id,'replayed',true);
  end if;

  select rate_bps into v_rate from public.kp_commission_rules
  where active_from <= now() and (active_until is null or active_until > now())
  order by active_from desc limit 1;
  if v_rate is null then raise exception 'no active commission rule' using errcode = '55000'; end if;

  -- Lock inventory rows in stable product-id order to reduce deadlocks.
  for v_item in
    select x.product_id, sum(x.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
    group by x.product_id order by x.product_id
  loop
    if v_item.product_id is null or v_item.quantity is null or v_item.quantity < 1 then
      raise exception 'invalid product quantity' using errcode = '22023';
    end if;
    select * into v_product from public.kp_products
    where id=v_item.product_id and status='published' for share;
    if not found then raise exception 'product unavailable' using errcode = 'P0002'; end if;
    if not exists(select 1 from public.kp_creators c where c.id=v_product.creator_id and c.status='active') then
      raise exception 'creator unavailable' using errcode = 'P0002';
    end if;
    select * into v_inventory from public.kp_inventory
    where product_id=v_item.product_id for update;
    if not found or v_inventory.quantity_on_hand - v_inventory.quantity_reserved < v_item.quantity then
      raise exception 'insufficient stock' using errcode = '23514';
    end if;
    v_total := v_total + v_product.price_kes * v_item.quantity;
  end loop;
  if v_total <= 0 then raise exception 'order total must be positive' using errcode = '22023'; end if;

  v_order_number := 'KP-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  v_payment_reference := 'KP_' || replace(gen_random_uuid()::text,'-','');
  insert into public.kp_orders(customer_user_id,customer_email,order_number,total_kes,payment_state)
  values (p_customer_user_id,lower(btrim(p_customer_email)),v_order_number,v_total,'pending')
  returning id into v_order_id;

  for v_creator in
    select p.creator_id from jsonb_to_recordset(p_items) as x(product_id uuid, quantity integer)
    join public.kp_products p on p.id=x.product_id
    group by p.creator_id order by p.creator_id
  loop
    insert into public.kp_creator_orders(order_id,creator_id,status)
    values(v_order_id,v_creator.creator_id,'awaiting_payment')
    returning id into v_creator_order_id;

    for v_item in
      select x.product_id,sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id uuid,quantity integer)
      join public.kp_products p on p.id=x.product_id
      where p.creator_id=v_creator.creator_id
      group by x.product_id order by x.product_id
    loop
      select * into v_product from public.kp_products where id=v_item.product_id;
      insert into public.kp_order_items(
        creator_order_id,creator_id,product_id,product_title_snapshot,
        unit_price_kes,quantity,commission_bps_snapshot
      ) values (
        v_creator_order_id,v_creator.creator_id,v_product.id,v_product.title,
        v_product.price_kes,v_item.quantity,v_rate
      );
      update public.kp_inventory
      set quantity_reserved=quantity_reserved+v_item.quantity,updated_at=now()
      where product_id=v_item.product_id;
      insert into public.kp_inventory_reservations(order_id,product_id,quantity,expires_at)
      values(v_order_id,v_item.product_id,v_item.quantity,now()+interval '20 minutes');
      insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
      values(v_item.product_id,'reserve',v_item.quantity,'order',v_order_id,'Checkout stock reservation');
    end loop;
  end loop;

  insert into public.kp_payments(order_id,provider,provider_reference,amount_kes,currency,state)
  values(v_order_id,'paystack',v_payment_reference,v_total,'KES','pending');
  update public.kp_checkout_idempotency
  set order_id=v_order_id,state='completed',completed_at=now()
  where id=v_existing.id;
  return jsonb_build_object(
    'order_id',v_order_id,'order_number',v_order_number,
    'payment_reference',v_payment_reference,'amount_kes',v_total,'currency','KES','replayed',false
  );
end;
$$;

create or replace function private.kp_record_verified_payment(
  p_provider_event_id text,
  p_payload_sha256 text,
  p_provider_reference text,
  p_amount_kes bigint,
  p_currency text,
  p_state text,
  p_provider_verified_at timestamptz
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_payment public.kp_payments%rowtype;
  v_receipt public.kp_payment_webhook_receipts%rowtype;
  v_event_id uuid;
  v_res public.kp_inventory_reservations%rowtype;
  v_item record;
begin
  if p_provider_event_id is null or p_provider_event_id = ''
     or p_payload_sha256 !~ '^[0-9a-f]{64}$'
     or p_state not in ('verified','failed','refunded','disputed')
     or p_currency <> 'KES' then
    raise exception 'invalid verified payment event' using errcode='22023';
  end if;

  insert into public.kp_payment_webhook_receipts(provider,provider_event_id,payload_sha256)
  values('paystack',p_provider_event_id,p_payload_sha256)
  on conflict(provider_event_id) do nothing;
  select * into strict v_receipt from public.kp_payment_webhook_receipts
  where provider_event_id=p_provider_event_id for update;
  if v_receipt.payload_sha256 <> p_payload_sha256 then
    raise exception 'provider event id payload conflict' using errcode='23505';
  end if;

  select * into strict v_payment from public.kp_payments
  where provider_reference=p_provider_reference for update;
  if v_payment.amount_kes <> p_amount_kes or v_payment.currency <> p_currency then
    raise exception 'verified payment amount or currency mismatch' using errcode='23514';
  end if;
  if exists(select 1 from public.kp_payment_state_events
            where provider_event_id=p_provider_event_id) then
    return jsonb_build_object('duplicate',true,'order_id',v_payment.order_id);
  end if;

  insert into public.kp_payment_state_events(
    payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
    provider_verified_at,payload_sha256
  ) values (
    v_payment.id,p_provider_event_id,p_state,p_amount_kes,p_currency,
    p_provider_reference,p_provider_verified_at,p_payload_sha256
  ) returning id into v_event_id;

  if p_state='verified' then
    update public.kp_orders set payment_state='verified' where id=v_payment.order_id and payment_state='pending';
    for v_res in select * from public.kp_inventory_reservations
      where order_id=v_payment.order_id and state='held' for update
    loop
      update public.kp_inventory
      set quantity_on_hand=quantity_on_hand-v_res.quantity,
          quantity_reserved=quantity_reserved-v_res.quantity,updated_at=now()
      where product_id=v_res.product_id
        and quantity_on_hand >= v_res.quantity and quantity_reserved >= v_res.quantity;
      if not found then raise exception 'inventory reservation invariant failed' using errcode='23514'; end if;
      update public.kp_inventory_reservations
      set state='committed',committed_at=now() where id=v_res.id;
      insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
      values(v_res.product_id,'sale',-v_res.quantity,'order',v_payment.order_id,'Verified Paystack payment');
    end loop;
    for v_item in
      select oi.id,oi.creator_id,oi.unit_price_kes,oi.quantity,oi.commission_bps_snapshot
      from public.kp_order_items oi
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_payment.order_id
    loop
      insert into public.kp_creator_ledger(
        creator_id,order_item_id,entry_type,amount_kes,eligibility_state,idempotency_key,metadata
      ) values (
        v_item.creator_id,v_item.id,'sale_pending',
        (v_item.unit_price_kes*v_item.quantity) -
          ((v_item.unit_price_kes*v_item.quantity*v_item.commission_bps_snapshot)/10000),
        'pending','sale:'||v_item.id::text,jsonb_build_object('payment_event_id',v_event_id)
      ) on conflict(idempotency_key) do nothing;
      insert into public.kp_ledger_state_events(ledger_entry_id,state,reason_code,reference_id)
      select id,'pending','payment_verified',v_event_id
      from public.kp_creator_ledger where idempotency_key='sale:'||v_item.id::text
      on conflict do nothing;
    end loop;
  elsif p_state in ('failed','refunded','disputed') then
    if p_state='failed' then
      update public.kp_orders set payment_state='failed' where id=v_payment.order_id and payment_state='pending';
      for v_res in select * from public.kp_inventory_reservations
        where order_id=v_payment.order_id and state='held' for update
      loop
        update public.kp_inventory set quantity_reserved=quantity_reserved-v_res.quantity,updated_at=now()
        where product_id=v_res.product_id and quantity_reserved>=v_res.quantity;
        update public.kp_inventory_reservations set state='released',released_at=now() where id=v_res.id;
        insert into public.kp_inventory_events(product_id,event_type,quantity_delta,reference_type,reference_id,reason)
        values(v_res.product_id,'release',-v_res.quantity,'order',v_payment.order_id,'Payment failed');
      end loop;
    else
      update public.kp_orders set payment_state=p_state where id=v_payment.order_id;
      insert into public.kp_ledger_state_events(ledger_entry_id,state,reason_code,reference_id)
      select l.id,'held',p_state,v_event_id
      from public.kp_creator_ledger l join public.kp_order_items oi on oi.id=l.order_item_id
      join public.kp_creator_orders co on co.id=oi.creator_order_id
      where co.order_id=v_payment.order_id;
    end if;
  end if;
  return jsonb_build_object('duplicate',false,'order_id',v_payment.order_id,'state',p_state);
end;
$$;

-- Browser roles cannot execute trusted checkout/payment functions. The Edge
-- Function uses the service role and performs Paystack verification before RPC.
revoke all on function private.kp_create_checkout(jsonb,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function private.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) from public,anon,authenticated;
grant execute on function private.kp_create_checkout(jsonb,uuid,text,text,text,text) to service_role;
grant execute on function private.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) to service_role;


-- ============================================================================
-- Append-only payment and ledger event guards
-- Source: supabase/review/20261214_kp_operations_event_guards.review.sql
-- ============================================================================

-- KREATIVE POD — APPEND-ONLY GUARDS FOR OPERATIONS EVENT STREAMS
-- Review only. Apply after foundation, onboarding addendum and operations kernel.

do $$
declare t text;
begin
  foreach t in array array[
    'kp_payment_state_events','kp_ledger_state_events',
    'kp_delivery_clearance_events','kp_payment_webhook_receipts'
  ] loop
    execute format('drop trigger if exists %I on public.%I',t||'_immutable',t);
    execute format(
      'create trigger %I before update or delete on public.%I for each row execute function private.kp_stage1_reject_mutation()',
      t||'_immutable',t
    );
  end loop;
end $$;

-- Only the first provider state event may transition a pending order automatically.
-- Later conflicting outcomes require an explicit reconciliation workflow; this
-- guard prevents a late success from consuming stock after a failed reservation.
create or replace function private.kp_guard_payment_state_transition()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_order_state text; v_request_role text;
begin
  select o.payment_state into v_order_state
  from public.kp_payments p
  join public.kp_orders o on o.id=p.order_id
  where p.id=new.payment_id
  for update of o;

  -- Normal checkout can only move a pending order to a first terminal result.
  -- A verified order may later be refunded/disputed only through the trusted
  -- service-role payment reconciliation path. Authenticated clients cannot
  -- set this verified JWT claim themselves.
  v_request_role := current_setting('request.jwt.claim.role',true);
  if v_order_state='pending' then
    return new;
  end if;
  if v_order_state='verified'
     and new.state in ('refunded','disputed')
     and v_request_role='service_role' then
    return new;
  end if;
  raise exception 'payment state transition requires authorized reconciliation' using errcode='55000';
end;
$$;
revoke all on function private.kp_guard_payment_state_transition() from public,anon,authenticated;
drop trigger if exists kp_payment_state_transition_guard on public.kp_payment_state_events;
create trigger kp_payment_state_transition_guard
before insert on public.kp_payment_state_events
for each row execute function private.kp_guard_payment_state_transition();


-- ============================================================================
-- Typed legacy shop materializer and reconciliation
-- Source: supabase/review/20261215_kp_legacy_shop_materializer.review.sql
-- ============================================================================

-- KREATIVE POD typed legacy shop materializer (review only).
-- Depends on foundation, Stage 1 addendum and 20261215 archive stage.
-- No historical ledger entries are created; legacy payments remain historical.

-- Protected typed legacy details supplement the immutable source archive.
-- These tables are private and never exposed through PostgREST browser grants.
create table if not exists private.kp_legacy_product_details (
  product_id uuid primary key references public.kp_products(id) on delete restrict,
  source_product_id uuid not null unique,
  image_url text,
  product_images text[] not null default '{}',
  size_options text[] not null default '{}',
  color_options text[] not null default '{}',
  customization_enabled boolean not null default false,
  customization_fee_kes numeric,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_order_private_details (
  order_id uuid primary key references public.kp_orders(id) on delete restrict,
  source_order_id uuid not null unique,
  customer_name text not null,
  customer_email text not null,
  customer_phone text not null,
  fulfillment_method text not null,
  delivery_details text not null default '',
  paid_at timestamptz,
  fulfillment_updated_at timestamptz,
  completed_at timestamptz,
  estimated_ready_date date,
  estimated_dispatch_date date,
  estimated_delivery_from date,
  estimated_delivery_to date,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_order_item_private_details (
  order_item_id uuid primary key references public.kp_order_items(id) on delete restrict,
  source_order_item_id uuid not null unique,
  selected_size text,
  selected_color text,
  custom_name text,
  custom_number text,
  customization_fee_kes numeric not null default 0,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

create table if not exists private.kp_legacy_payment_evidence (
  payment_id uuid primary key references public.kp_payments(id) on delete restrict,
  source_payment_id uuid not null unique,
  provider_payload jsonb not null default '{}'::jsonb,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}$'),
  imported_at timestamptz not null default now()
);

revoke all on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence
from public,anon,authenticated;
grant select,insert on private.kp_legacy_product_details,private.kp_legacy_order_private_details,
  private.kp_legacy_order_item_private_details,private.kp_legacy_payment_evidence to service_role;

do $$
declare t text;
begin
  foreach t in array array[
    'kp_legacy_product_details','kp_legacy_order_private_details',
    'kp_legacy_order_item_private_details','kp_legacy_payment_evidence'
  ] loop
    execute format('drop trigger if exists %I on private.%I',t||'_immutable',t);
    execute format(
      'create trigger %I before update or delete on private.%I for each row execute function private.kp_stage1_reject_mutation()',
      t||'_immutable',t
    );
  end loop;
end $$;

create or replace function private.kp_legacy_deterministic_uuid(p_entity text,p_source_id text)
returns uuid language plpgsql immutable set search_path = ''
as $$
declare h text;
begin
  h := md5('timau-union-fc-shop:' || p_entity || ':' || p_source_id);
  return (substr(h,1,8)||'-'||substr(h,9,4)||'-5'||substr(h,14,3)||'-a'||substr(h,18,3)||'-'||substr(h,21,12))::uuid;
end;
$$;
revoke all on function private.kp_legacy_deterministic_uuid(text,text) from public,anon,authenticated;

create or replace function private.kp_materialize_legacy_shop_batch(
  p_batch_id uuid,p_creator_id uuid,p_dry_run boolean default true
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  r_row record; v jsonb; v_id uuid; v_target uuid; v_creator uuid;
  v_category_id uuid; v_slug text; v_order_id uuid; v_creator_order_id uuid;
  v_product_id uuid; v_item_id uuid; v_event_id uuid;
  v_count_products bigint:=0; v_count_inventory bigint:=0;
  v_count_orders bigint:=0; v_count_suborders bigint:=0;
  v_count_items bigint:=0; v_count_payments bigint:=0;
  v_count_stock_events bigint:=0; v_count_fulfilment bigint:=0;
  v_order_status text; v_payment_state text; v_suborder_status text;
  v_event_type text; v_amount numeric; v_price numeric;
  v_archived_count bigint; v_source_count bigint;
  v_order_mismatch_count bigint; v_payment_mismatch_count bigint;
  v_snapshot_check jsonb;
  v_order_reconciliation jsonb := '[]'::jsonb;
  v_payment_reconciliation jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('kp-legacy-materialize:'||p_batch_id::text,0));
  if not exists(select 1 from public.kp_migration_batches b where b.id=p_batch_id
    and b.source_system='timau_union_fc_shop' and b.state in ('planned','running','validated')) then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;
  select id into v_creator from public.kp_creators where id=p_creator_id and status='active';
  if v_creator is null then
    raise exception 'verified active Timau Union FC marketplace creator is required' using errcode='23514';
  end if;

  -- Re-check the live source against the captured archive and hold SHARE locks
  -- for this transaction. No typed rows are materialized from a stale snapshot.
  v_snapshot_check:=private.kp_capture_legacy_shop_snapshot(p_batch_id,true);
  if v_snapshot_check->>'status'<>'preview_only' then
    raise exception 'legacy source changed or no longer reconciles with archived snapshot' using errcode='23514';
  end if;

  -- A deterministic creator binding must never silently change between retries.
  if exists(select 1 from public.kp_products p
    join public.kp_source_record_map m on m.target_entity='kp_products' and m.target_record_id=p.id
    where m.source_system='timau_union_fc_shop' and p.id in (
      select private.kp_legacy_deterministic_uuid('product',source_record_id)
      from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products'
    ) and p.creator_id<>p_creator_id) then
    raise exception 'legacy products are already bound to a different creator' using errcode='23505';
  end if;

  -- If a source row was imported before, its canonical payload must be identical.
  -- Changes require a separately reviewed correction workflow; never overwrite history.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
    where ar.batch_id=p_batch_id and m.source_payload_sha256<>ar.source_payload_sha256
  ) then
    raise exception 'previously imported source row changed; correction workflow required' using errcode='23514';
  end if;

  -- Every one of the six source tables must have a complete archive snapshot.
  for r_row in select unnest(array['shop_products','shop_orders','shop_order_items','shop_payments','shop_stock_movements','shop_fulfillment_events']) entity loop
    execute format('select count(*) from public.%I',r_row.entity) into v_source_count;
    select count(*) into v_archived_count from private.kp_legacy_shop_archive
      where source_system='timau_union_fc_shop' and source_entity=r_row.entity and batch_id=p_batch_id;
    if v_source_count<>v_archived_count then
      raise exception 'archive incomplete for %, source %, archived %',r_row.entity,v_source_count,v_archived_count using errcode='23514';
    end if;
  end loop;

  -- Stock balances must match the movement ledger per product at the source snapshot.
  if exists(
    select 1 from private.kp_legacy_shop_archive p
    where p.batch_id=p_batch_id and p.source_entity='shop_products'
      and (p.source_payload->>'stock_quantity')::bigint <>
        coalesce((
          select sum((m.source_payload->>'quantity_change')::bigint)
          from private.kp_legacy_shop_archive m
          where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
            and m.source_payload->>'product_id'=p.source_record_id
        ),0)
  ) then
    raise exception 'per-product stock quantity does not match legacy stock movements' using errcode='23514';
  end if;

  -- Every recorded stock movement must have an internally consistent before/after balance.
  if exists(
    select 1 from private.kp_legacy_shop_archive m
    where m.batch_id=p_batch_id and m.source_entity='shop_stock_movements'
      and (m.source_payload->>'quantity_before')::bigint
        + (m.source_payload->>'quantity_change')::bigint
        <> (m.source_payload->>'quantity_after')::bigint
  ) then
    raise exception 'legacy stock movement before/change/after arithmetic mismatch' using errcode='23514';
  end if;

  -- Reconcile each order independently: order amount = item lines + customisation fees.
  select count(*) into v_order_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (o.source_payload->>'amount_kes')::numeric <>
      coalesce((
        select sum((i.source_payload->>'line_total_kes')::numeric
          + coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
        from private.kp_legacy_shop_archive i
        where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
          and i.source_payload->>'order_id'=o.source_record_id
      ),0);
  if v_order_mismatch_count>0 then
    raise exception '% legacy orders do not reconcile to their line totals and customisation fees',v_order_mismatch_count using errcode='23514';
  end if;

  -- Every successful payment must match its order total. Failed/initialized
  -- attempts are preserved but are not counted as captured revenue.
  select count(*) into v_payment_mismatch_count
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders'
    and (
      (lower(o.source_payload->>'status')='paid' and not exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric=(o.source_payload->>'amount_kes')::numeric
      ))
      or (lower(o.source_payload->>'status')<>'paid' and exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
      ))
      or (select count(*) from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success')>1
      or exists(
        select 1 from private.kp_legacy_shop_archive p
        where p.batch_id=p_batch_id and p.source_entity='shop_payments'
          and p.source_payload->>'order_id'=o.source_record_id
          and lower(p.source_payload->>'status')='success'
          and (p.source_payload->>'amount_kes')::numeric<>(o.source_payload->>'amount_kes')::numeric
      )
    );
  if v_payment_mismatch_count>0 then
    raise exception '% successful legacy payments do not match their order totals',v_payment_mismatch_count using errcode='23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'order_amount_kes',(o.source_payload->>'amount_kes')::numeric,
    'line_total_plus_customization_kes',coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0),
    'difference_kes',(o.source_payload->>'amount_kes')::numeric-coalesce((
      select sum((i.source_payload->>'line_total_kes')::numeric
        +coalesce((i.source_payload->>'customization_fee_kes')::numeric,0))
      from private.kp_legacy_shop_archive i
      where i.batch_id=p_batch_id and i.source_entity='shop_order_items'
        and i.source_payload->>'order_id'=o.source_record_id
    ),0)
  ) order by o.source_record_id),'[]'::jsonb)
  into v_order_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  select coalesce(jsonb_agg(jsonb_build_object(
    'source_order_id',o.source_record_id,
    'all_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
    ),0),
    'successful_payment_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    ),0),
    'non_success_payment_attempts_kes',coalesce((
      select sum((p.source_payload->>'amount_kes')::numeric)
      from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')<>'success'
    ),0),
    'successful_payment_count',(
      select count(*) from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=o.source_record_id
        and lower(p.source_payload->>'status')='success'
    )
  ) order by o.source_record_id),'[]'::jsonb)
  into v_payment_reconciliation
  from private.kp_legacy_shop_archive o
  where o.batch_id=p_batch_id and o.source_entity='shop_orders';

  -- Dry run reports target counts and validates numeric amounts without writes.
  if p_dry_run then
    select count(*) into v_count_products from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products';
    select count(*) into v_count_orders from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders';
    select count(*) into v_count_items from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items';
    select count(*) into v_count_payments from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments';
    select count(*) into v_count_stock_events from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements';
    select count(*) into v_count_fulfilment from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events';
    if exists(select 1 from private.kp_legacy_shop_archive where batch_id=p_batch_id and
      ((source_entity='shop_order_items' and (source_payload->>'quantity')::integer<=0)
       or (source_entity='shop_products' and mod((source_payload->>'price_kes')::numeric,1)<>0)
       or (source_entity='shop_orders' and mod((source_payload->>'amount_kes')::numeric,1)<>0)
       or (source_entity='shop_order_items' and (mod((source_payload->>'unit_price_kes')::numeric,1)<>0 or mod((source_payload->>'line_total_kes')::numeric,1)<>0))
       or (source_entity='shop_payments' and mod((source_payload->>'amount_kes')::numeric,1)<>0))) then
      raise exception 'fractional KES amount cannot be represented in integer marketplace ledger columns' using errcode='23514';
    end if;
    return jsonb_build_object('batch_id',p_batch_id,'dry_run',true,'status','preview_only',
      'counts',jsonb_build_object('products',v_count_products,'orders',v_count_orders,'items',v_count_items,
      'payments',v_count_payments,'stock_movements',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
      'historical_ledger_entries',0,'order_total_mismatches',v_order_mismatch_count,'successful_payment_mismatches',v_payment_mismatch_count,'per_order_amount_reconciliation',v_order_reconciliation,'per_order_payment_reconciliation',v_payment_reconciliation,'customer_and_provider_details','preserved in private source archive only');
  end if;

  -- Products and their current inventory balances.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_products' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('product',r_row.source_record_id);
    v_slug:=coalesce(nullif(trim(both '-' from regexp_replace(lower(v->>'name'),'[^a-z0-9]+','-','g')),''),'legacy-product')||'-'||right(replace(r_row.source_record_id,'-',''),8);
    select id into v_category_id from public.kp_categories where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    if v_category_id is null then
      insert into public.kp_categories(name,slug,active,sort_order)
      values(coalesce(nullif(v->>'category',''),'Other'),
        coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other'),true,0)
      on conflict(slug) do nothing;
      select id into strict v_category_id from public.kp_categories
      where slug=coalesce(nullif(trim(both '-' from regexp_replace(lower(coalesce(v->>'category','Other')),'[^a-z0-9]+','-','g')),''),'other');
    end if;
    v_price:=(v->>'price_kes')::numeric;
    if v_price<0 or mod(v_price,1)<>0 then raise exception 'invalid product KES price for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_products(id,creator_id,category_id,title,slug,description,price_kes,status,created_at,updated_at)
    values(v_id,p_creator_id,v_category_id,v->>'name',v_slug,coalesce(v->>'description',''),v_price::bigint,
      case when coalesce((v->>'active')::boolean,false) then 'pending_review' else 'archived' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_inventory(product_id,quantity_on_hand,quantity_reserved,updated_at)
    values(v_id,coalesce((v->>'stock_quantity')::integer,0),0,coalesce(nullif(v->>'updated_at','')::timestamptz,now()))
    on conflict(product_id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_products',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_products',r_row.source_record_id,'kp_inventory',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_product_details(
      product_id,source_product_id,image_url,product_images,size_options,color_options,
      customization_enabled,customization_fee_kes,source_payload_sha256
    ) values (
      v_id,(r_row.source_record_id)::uuid,v->>'image_url',
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'product_images','[]'::jsonb))),'{}'::text[]),
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'size_options','[]'::jsonb))),'{}'::text[]),
      coalesce(array(select jsonb_array_elements_text(coalesce(v->'color_options','[]'::jsonb))),'{}'::text[]),
      coalesce((v->>'customization_enabled')::boolean,false),
      nullif(v->>'customization_fee_kes','')::numeric,r_row.source_payload_sha256
    ) on conflict(product_id) do nothing;
    v_count_products:=v_count_products+1; v_count_inventory:=v_count_inventory+1;
  end loop;

  -- Parent orders and their single Timau Union FC creator suborder.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_orders' order by source_record_id loop
    v:=r_row.source_payload; v_order_id:=private.kp_legacy_deterministic_uuid('order',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',r_row.source_record_id);
    v_payment_state:=case when lower(v->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p where p.batch_id=p_batch_id and p.source_entity='shop_payments'
      and p.source_payload->>'order_id'=r_row.source_record_id and lower(p.source_payload->>'status')='success') then 'verified'
      when lower(v->>'status') in ('expired','cancelled','failed') then 'failed' else 'pending' end;
    v_suborder_status:=case when v_payment_state='failed' then 'cancelled' when v_payment_state<>'verified' then 'awaiting_payment'
      when lower(v->>'fulfillment_status') in ('ready','ready_for_collection') then 'ready'
      when lower(v->>'fulfillment_status') in ('dispatched','in_transit') then 'dispatched'
      when lower(v->>'fulfillment_status') in ('delivered','collected','cancelled','exception') then lower(v->>'fulfillment_status')
      else 'processing' end;
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid order KES amount for %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_orders(id,customer_user_id,customer_email,order_number,currency,total_kes,payment_state,created_at)
    values(v_order_id,
      case when nullif(v->>'customer_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'customer_id')::uuid) then (v->>'customer_id')::uuid else null end,
      null,v->>'order_number',coalesce(v->>'currency','KES'),v_amount::bigint,'pending',
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_creator_orders(id,order_id,creator_id,status,created_at)
    values(v_creator_order_id,v_order_id,p_creator_id,v_suborder_status,coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_orders',v_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_orders',r_row.source_record_id,'kp_creator_orders',v_creator_order_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_order_private_details(
      order_id,source_order_id,customer_name,customer_email,customer_phone,fulfillment_method,
      delivery_details,paid_at,fulfillment_updated_at,completed_at,estimated_ready_date,
      estimated_dispatch_date,estimated_delivery_from,estimated_delivery_to,source_payload_sha256
    ) values (
      v_order_id,(r_row.source_record_id)::uuid,v->>'customer_name',v->>'customer_email',
      v->>'customer_phone',v->>'fulfillment',coalesce(v->>'delivery_details',''),
      nullif(v->>'paid_at','')::timestamptz,nullif(v->>'fulfillment_updated_at','')::timestamptz,
      nullif(v->>'completed_at','')::timestamptz,nullif(v->>'estimated_ready_date','')::date,
      nullif(v->>'estimated_dispatch_date','')::date,nullif(v->>'estimated_delivery_from','')::date,
      nullif(v->>'estimated_delivery_to','')::date,r_row.source_payload_sha256
    ) on conflict(order_id) do nothing;
    v_count_orders:=v_count_orders+1; v_count_suborders:=v_count_suborders+1;
  end loop;

  -- Line items retain the immutable product/price snapshot. Personalisation,
  -- selected options and customisation fees remain in the private JSON archive.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_order_items' order by source_record_id loop
    v:=r_row.source_payload; v_item_id:=private.kp_legacy_deterministic_uuid('order-item',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id and co.creator_id=p_creator_id)
      or not exists(select 1 from public.kp_products p where p.id=v_product_id and p.creator_id=p_creator_id) then
      raise exception 'order item % has unmapped parent or product',r_row.source_record_id using errcode='23503';
    end if;
    v_price:=(v->>'unit_price_kes')::numeric;
    if mod(v_price,1)<>0 or v_price<0 then raise exception 'invalid line unit price %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_order_items(id,creator_order_id,creator_id,product_id,product_title_snapshot,unit_price_kes,quantity,commission_bps_snapshot,created_at)
    values(v_item_id,v_creator_order_id,p_creator_id,v_product_id,v->>'product_name',v_price::bigint,(v->>'quantity')::integer,0,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_order_items',r_row.source_record_id,'kp_order_items',v_item_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_order_item_private_details(
      order_item_id,source_order_item_id,selected_size,selected_color,custom_name,custom_number,
      customization_fee_kes,source_payload_sha256
    ) values (
      v_item_id,(r_row.source_record_id)::uuid,v->>'selected_size',v->>'selected_color',
      v->>'custom_name',v->>'custom_number',coalesce(nullif(v->>'customization_fee_kes','')::numeric,0),
      r_row.source_payload_sha256
    ) on conflict(order_item_id) do nothing;
    v_count_items:=v_count_items+1;
  end loop;

  -- Payments are historical evidence only. No webhook replay or creator ledger.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_payments' order by source_record_id loop
    v:=r_row.source_payload; v_id:=private.kp_legacy_deterministic_uuid('payment',r_row.source_record_id);
    v_order_id:=private.kp_legacy_deterministic_uuid('order',v->>'order_id');
    v_amount:=(v->>'amount_kes')::numeric;
    if mod(v_amount,1)<>0 or v_amount<0 then raise exception 'invalid payment KES amount %',r_row.source_record_id using errcode='23514'; end if;
    insert into public.kp_payments(id,order_id,provider,provider_reference,amount_kes,currency,verified_at,state,created_at)
    values(v_id,v_order_id,coalesce(v->>'provider','legacy'),v->>'reference',v_amount::bigint,'KES',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      case when lower(v->>'status')='success' then 'verified' when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'pending' end,
      coalesce(nullif(v->>'created_at','')::timestamptz,now()))
    on conflict(id) do nothing;
    if exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id) then
      if not exists(select 1 from public.kp_payment_state_events e
        where e.provider_event_id='legacy_import:'||r_row.source_record_id
          and e.payment_id=v_id and e.amount_kes=v_amount::bigint
          and e.payload_sha256=r_row.source_payload_sha256) then
        raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
      end if;
    else
      insert into public.kp_payment_state_events(
      payment_id,provider_event_id,state,amount_kes,currency,provider_reference,
      provider_verified_at,payload_sha256,created_at
      ) values (
      v_id,'legacy_import:'||r_row.source_record_id,
      case when lower(v->>'status')='success' then 'verified'
        when lower(v->>'status') in ('failed','cancelled') or exists(select 1 from private.kp_legacy_shop_archive o where o.batch_id=p_batch_id and o.source_entity='shop_orders' and o.source_record_id=v->>'order_id' and lower(o.source_payload->>'status')='expired') then 'failed' else 'initialized' end,
      v_amount::bigint,'KES',v->>'reference',
      case when lower(v->>'status')='success' then nullif(v->>'verified_at','')::timestamptz else null end,
      r_row.source_payload_sha256,coalesce(nullif(v->>'created_at','')::timestamptz,now())
      );
    if not exists(select 1 from public.kp_payment_state_events e
      where e.provider_event_id='legacy_import:'||r_row.source_record_id
        and e.payment_id=v_id and e.amount_kes=v_amount::bigint
        and e.payload_sha256=r_row.source_payload_sha256) then
      raise exception 'legacy payment state event conflicts with existing event %',r_row.source_record_id using errcode='23505';
    end if;

    end if;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_payments',r_row.source_record_id,'kp_payments',v_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    insert into private.kp_legacy_payment_evidence(payment_id,source_payment_id,provider_payload,source_payload_sha256)
    values(v_id,(r_row.source_record_id)::uuid,coalesce(v->'provider_payload','{}'::jsonb),r_row.source_payload_sha256)
    on conflict(payment_id) do nothing;
    v_count_payments:=v_count_payments+1;
  end loop;

  -- Payment state events are written while parent orders remain pending, then
  -- the compatibility payment_state snapshot is advanced to the historical
  -- verified/failed/pending result. No webhook is replayed and no ledger entry
  -- or inventory deduction is generated.
  update public.kp_orders o set payment_state=case
    when lower(ar.source_payload->>'status')='paid' and exists(
      select 1 from private.kp_legacy_shop_archive p
      where p.batch_id=p_batch_id and p.source_entity='shop_payments'
        and p.source_payload->>'order_id'=ar.source_record_id
        and lower(p.source_payload->>'status')='success') then 'verified'
    when lower(ar.source_payload->>'status') in ('expired','cancelled','failed') then 'failed'
    else 'pending' end
  from private.kp_legacy_shop_archive ar
  where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
    and o.id=private.kp_legacy_deterministic_uuid('order',ar.source_record_id);

  -- All source stock movements are imported once; current inventory is sourced
  -- from shop_products.stock_quantity and independently reconciled by archive stage.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_stock_movements' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('stock-movement',r_row.source_record_id);
    v_product_id:=private.kp_legacy_deterministic_uuid('product',v->>'product_id');
    if not exists(select 1 from public.kp_inventory i where i.product_id=v_product_id) then
      raise exception 'stock movement % has unmapped product',r_row.source_record_id using errcode='23503';
    end if;
    insert into public.kp_inventory_events(
      id,product_id,event_type,quantity_delta,reference_type,reference_id,actor_user_id,reason,created_at
    ) values(
      v_event_id,v_product_id,
      case lower(v->>'movement_type') when 'opening_stock' then 'opening' when 'sale' then 'sale' else 'adjustment' end,
      (v->>'quantity_change')::integer,
      case when nullif(v->>'order_id','') is not null then 'legacy_order' else 'legacy_stock_movement' end,
      case when nullif(v->>'order_id','') is not null
        then private.kp_legacy_deterministic_uuid('order',v->>'order_id') else v_event_id end,
      case when nullif(v->>'actor_id','') is not null and exists(
        select 1 from auth.users u where u.id=(v->>'actor_id')::uuid
      ) then (v->>'actor_id')::uuid else null end,
      v->>'reason',coalesce(nullif(v->>'created_at','')::timestamptz,now())
    )
    on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_stock_movements',r_row.source_record_id,'kp_inventory_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_stock_events:=v_count_stock_events+1;
  end loop;

  -- Exact source statuses, actors and notes remain in private archive; normalized
  -- marketplace event types provide the operational history projection.
  for r_row in select * from private.kp_legacy_shop_archive where batch_id=p_batch_id and source_entity='shop_fulfillment_events' order by source_record_id loop
    v:=r_row.source_payload; v_event_id:=private.kp_legacy_deterministic_uuid('fulfilment-event',r_row.source_record_id);
    v_creator_order_id:=private.kp_legacy_deterministic_uuid('creator-order',v->>'order_id');
    if not exists(select 1 from public.kp_creator_orders co where co.id=v_creator_order_id) then
      raise exception 'fulfilment event % has unmapped order',r_row.source_record_id using errcode='23503';
    end if;
    v_event_type:=case lower(v->>'new_status')
      when 'processing' then 'processing' when 'ready' then 'ready' when 'dispatched' then 'dispatched'
      when 'delivered' then 'delivery_confirmed' when 'collected' then 'collection_confirmed'
      when 'failed_delivery' then 'failed_delivery' when 'returned' then 'returned' when 'cancelled' then 'cancelled'
      else 'processing' end;
    insert into public.kp_fulfilment_events(
      id,creator_order_id,event_type,actor_user_id,confirmation_source,evidence_reference,reason,occurred_at,created_at
    ) values(
      v_event_id,v_creator_order_id,v_event_type,
      case when nullif(v->>'actor_id','') is not null and exists(select 1 from auth.users u where u.id=(v->>'actor_id')::uuid) then (v->>'actor_id')::uuid else null end,
      null,
      null,
      concat_ws(' | ',nullif(v->>'previous_status',''),nullif(v->>'new_status',''),nullif(v->>'note','')),
      coalesce(nullif(v->>'created_at','')::timestamptz,now()),coalesce(nullif(v->>'created_at','')::timestamptz,now())
    ) on conflict(id) do nothing;
    insert into public.kp_source_record_map(source_system,source_entity,source_record_id,target_entity,target_record_id,batch_id,source_payload_sha256,source_updated_at)
    values('timau_union_fc_shop','shop_fulfillment_events',r_row.source_record_id,'kp_fulfilment_events',v_event_id,p_batch_id,r_row.source_payload_sha256,r_row.source_updated_at)
    on conflict(source_system,source_entity,source_record_id,target_entity) do nothing;
    v_count_fulfilment:=v_count_fulfilment+1;
  end loop;

  -- Validate every deterministic target against its archived source before
  -- accepting a retry. ON CONFLICT DO NOTHING is never treated as proof of equality.
  if exists(
    select 1 from private.kp_legacy_shop_archive a
    join public.kp_products p
      on p.id=private.kp_legacy_deterministic_uuid('product',a.source_record_id)
    where a.batch_id=p_batch_id and a.source_entity='shop_products'
      and (p.creator_id<>p_creator_id
        or p.title is distinct from a.source_payload->>'name'
        or p.price_kes is distinct from (a.source_payload->>'price_kes')::bigint)
  ) then raise exception 'existing product target differs from archived source' using errcode='23505'; end if;

  if exists(
    select 1 from private.kp_legacy_shop_archive a
    join public.kp_inventory i
      on i.product_id=private.kp_legacy_deterministic_uuid('product',a.source_record_id)
    where a.batch_id=p_batch_id and a.source_entity='shop_products'
      and i.quantity_on_hand is distinct from (a.source_payload->>'stock_quantity')::integer
  ) then raise exception 'existing inventory target differs from archived stock balance' using errcode='23505'; end if;

  if exists(
    select 1 from private.kp_legacy_shop_archive a
    join public.kp_orders o
      on o.id=private.kp_legacy_deterministic_uuid('order',a.source_record_id)
    where a.batch_id=p_batch_id and a.source_entity='shop_orders'
      and (o.order_number is distinct from a.source_payload->>'order_number'
        or o.total_kes is distinct from (a.source_payload->>'amount_kes')::bigint)
  ) then raise exception 'existing order target differs from archived source' using errcode='23505'; end if;

  if exists(
    select 1 from private.kp_legacy_shop_archive a
    join public.kp_order_items oi
      on oi.id=private.kp_legacy_deterministic_uuid('order-item',a.source_record_id)
    where a.batch_id=p_batch_id and a.source_entity='shop_order_items'
      and (oi.product_title_snapshot is distinct from a.source_payload->>'product_name'
        or oi.unit_price_kes is distinct from (a.source_payload->>'unit_price_kes')::bigint
        or oi.quantity is distinct from (a.source_payload->>'quantity')::integer)
  ) then raise exception 'existing order-item target differs from archived source' using errcode='23505'; end if;

  if exists(
    select 1 from private.kp_legacy_shop_archive a
    join public.kp_payments p
      on p.id=private.kp_legacy_deterministic_uuid('payment',a.source_record_id)
    where a.batch_id=p_batch_id and a.source_entity='shop_payments'
      and (p.provider_reference is distinct from a.source_payload->>'reference'
        or p.amount_kes is distinct from (a.source_payload->>'amount_kes')::bigint)
  ) then raise exception 'existing payment target differs from archived source' using errcode='23505'; end if;

  -- Every expected source mapping must point to the deterministic target ID.
  -- A pre-existing mapping to a different target is a hard conflict, not a no-op.
  if exists(
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_products'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_products'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('product',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_creator_orders'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_orders'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('creator-order',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_order_items'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_order_items'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('order-item',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_payments'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_payments'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('payment',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_inventory_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_stock_movements'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('stock-movement',ar.source_record_id)
    union all
    select 1 from private.kp_legacy_shop_archive ar
    join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop'
     and m.source_entity=ar.source_entity and m.source_record_id=ar.source_record_id
     and m.target_entity='kp_fulfilment_events'
    where ar.batch_id=p_batch_id and ar.source_entity='shop_fulfillment_events'
      and m.target_record_id<>private.kp_legacy_deterministic_uuid('fulfilment-event',ar.source_record_id)
  ) then
    raise exception 'source mapping points to a non-deterministic target' using errcode='23505';
  end if;

  -- Source mappings must resolve to exactly one existing target row. Unique
  -- constraints prevent duplicate source->target and target->source bindings.
  if exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.source_system,m.source_entity,m.source_record_id,m.target_entity having count(*)>1)
    or exists(select 1 from public.kp_source_record_map m where m.batch_id=p_batch_id
    group by m.target_entity,m.target_record_id having count(*)>1) then
    raise exception 'duplicate source or target mapping detected' using errcode='23505';
  end if;

  update public.kp_migration_batches set state='validated',dry_run=false,completed_at=clock_timestamp(),
    reconciliation_summary=jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,
      'orders',v_count_orders,'creator_orders',v_count_suborders,'order_items',v_count_items,
      'payments',v_count_payments,'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment,
      'historical_ledger_entries',0)
  where id=p_batch_id;
  return jsonb_build_object('batch_id',p_batch_id,'dry_run',false,'status','materialized',
    'counts',jsonb_build_object('products',v_count_products,'inventory',v_count_inventory,'orders',v_count_orders,
      'creator_orders',v_count_suborders,'order_items',v_count_items,'payments',v_count_payments,
      'stock_events',v_count_stock_events,'fulfilment_events',v_count_fulfilment),
    'historical_ledger_entries',0);
end;
$$;
revoke all on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function private.kp_materialize_legacy_shop_batch(uuid,uuid,boolean) to service_role;


-- Per-record reconciliation manifest. It is generated from the frozen archive,
-- not copied from a manually prepared report. Each source row has one or more
-- expected target representations and is checked against its actual mapping,
-- target row and protected typed historical detail.
create or replace function private.kp_legacy_shop_reconciliation_manifest(
  p_batch_id uuid,p_creator_id uuid
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare v_manifest jsonb;
begin
  if not exists(select 1 from public.kp_migration_batches b
    where b.id=p_batch_id and b.source_system='timau_union_fc_shop') then
    raise exception 'valid Timau legacy migration batch required' using errcode='22023';
  end if;

  with expected as (
    select a.source_entity,a.source_record_id,'kp_products'::text target_entity,
      private.kp_legacy_deterministic_uuid('product',a.source_record_id) target_record_id,
      a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_products'
    union all
    select a.source_entity,a.source_record_id,'kp_inventory',
      private.kp_legacy_deterministic_uuid('product',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_products'
    union all
    select a.source_entity,a.source_record_id,'kp_orders',
      private.kp_legacy_deterministic_uuid('order',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_orders'
    union all
    select a.source_entity,a.source_record_id,'kp_creator_orders',
      private.kp_legacy_deterministic_uuid('creator-order',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_orders'
    union all
    select a.source_entity,a.source_record_id,'kp_order_items',
      private.kp_legacy_deterministic_uuid('order-item',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_order_items'
    union all
    select a.source_entity,a.source_record_id,'kp_payments',
      private.kp_legacy_deterministic_uuid('payment',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_payments'
    union all
    select a.source_entity,a.source_record_id,'kp_inventory_events',
      private.kp_legacy_deterministic_uuid('stock-movement',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_stock_movements'
    union all
    select a.source_entity,a.source_record_id,'kp_fulfilment_events',
      private.kp_legacy_deterministic_uuid('fulfilment-event',a.source_record_id),a.source_payload_sha256,a.source_payload
    from private.kp_legacy_shop_archive a where a.batch_id=p_batch_id and a.source_entity='shop_fulfillment_events'
  ), inspected as (
    select e.*,
      m.target_record_id mapped_target_record_id,
      m.source_payload_sha256 mapped_payload_sha256,
      m.batch_id mapped_batch_id,
      (m.id is not null) mapping_exists,
      (m.id is not null and m.target_record_id=e.target_record_id) mapping_matches,
      (m.id is not null and m.source_payload_sha256=e.source_payload_sha256) mapping_payload_matches,
      case e.target_entity
        when 'kp_products' then exists(select 1 from public.kp_products p where p.id=e.target_record_id)
        when 'kp_inventory' then exists(select 1 from public.kp_inventory i where i.product_id=e.target_record_id)
        when 'kp_orders' then exists(select 1 from public.kp_orders o where o.id=e.target_record_id)
        when 'kp_creator_orders' then exists(select 1 from public.kp_creator_orders co where co.id=e.target_record_id)
        when 'kp_order_items' then exists(select 1 from public.kp_order_items oi where oi.id=e.target_record_id)
        when 'kp_payments' then exists(select 1 from public.kp_payments p where p.id=e.target_record_id)
        when 'kp_inventory_events' then exists(select 1 from public.kp_inventory_events ie where ie.id=e.target_record_id)
        when 'kp_fulfilment_events' then exists(select 1 from public.kp_fulfilment_events fe where fe.id=e.target_record_id)
        else false end target_exists,
      case e.target_entity
        when 'kp_products' then exists(select 1 from public.kp_products p where p.id=e.target_record_id
          and p.creator_id=p_creator_id and p.title=e.source_payload->>'name'
          and p.price_kes=(e.source_payload->>'price_kes')::bigint)
        when 'kp_inventory' then exists(select 1 from public.kp_inventory i where i.product_id=e.target_record_id
          and i.quantity_on_hand=(e.source_payload->>'stock_quantity')::integer)
        when 'kp_orders' then exists(select 1 from public.kp_orders o where o.id=e.target_record_id
          and o.order_number=e.source_payload->>'order_number'
          and o.total_kes=(e.source_payload->>'amount_kes')::bigint)
        when 'kp_creator_orders' then exists(select 1 from public.kp_creator_orders co where co.id=e.target_record_id
          and co.order_id=private.kp_legacy_deterministic_uuid('order',e.source_record_id)
          and co.creator_id=p_creator_id)
        when 'kp_order_items' then exists(select 1 from public.kp_order_items oi where oi.id=e.target_record_id
          and oi.product_title_snapshot=e.source_payload->>'product_name'
          and oi.unit_price_kes=(e.source_payload->>'unit_price_kes')::bigint
          and oi.quantity=(e.source_payload->>'quantity')::integer)
        when 'kp_payments' then exists(select 1 from public.kp_payments p where p.id=e.target_record_id
          and p.provider_reference=e.source_payload->>'reference'
          and p.amount_kes=(e.source_payload->>'amount_kes')::bigint)
        when 'kp_inventory_events' then exists(select 1 from public.kp_inventory_events ie where ie.id=e.target_record_id
          and ie.product_id=private.kp_legacy_deterministic_uuid('product',e.source_payload->>'product_id')
          and ie.quantity_delta=(e.source_payload->>'quantity_change')::integer)
        when 'kp_fulfilment_events' then exists(select 1 from public.kp_fulfilment_events fe where fe.id=e.target_record_id
          and fe.creator_order_id=private.kp_legacy_deterministic_uuid('creator-order',e.source_payload->>'order_id'))
        else false end target_content_matches,
      case e.source_entity
        when 'shop_products' then exists(select 1 from private.kp_legacy_product_details d
          where d.product_id=private.kp_legacy_deterministic_uuid('product',e.source_record_id)
            and d.source_product_id=e.source_record_id::uuid and d.source_payload_sha256=e.source_payload_sha256)
        when 'shop_orders' then exists(select 1 from private.kp_legacy_order_private_details d
          where d.order_id=private.kp_legacy_deterministic_uuid('order',e.source_record_id)
            and d.source_order_id=e.source_record_id::uuid and d.source_payload_sha256=e.source_payload_sha256)
        when 'shop_order_items' then exists(select 1 from private.kp_legacy_order_item_private_details d
          where d.order_item_id=private.kp_legacy_deterministic_uuid('order-item',e.source_record_id)
            and d.source_order_item_id=e.source_record_id::uuid and d.source_payload_sha256=e.source_payload_sha256)
        when 'shop_payments' then exists(select 1 from private.kp_legacy_payment_evidence d
          where d.payment_id=private.kp_legacy_deterministic_uuid('payment',e.source_record_id)
            and d.source_payment_id=e.source_record_id::uuid and d.source_payload_sha256=e.source_payload_sha256)
        else true end private_details_exist
    from expected e
    left join public.kp_source_record_map m
      on m.source_system='timau_union_fc_shop' and m.source_entity=e.source_entity
     and m.source_record_id=e.source_record_id and m.target_entity=e.target_entity
  ), duplicate_source as (
    select count(*) n from (
      select source_system,source_entity,source_record_id,target_entity
      from public.kp_source_record_map group by 1,2,3,4 having count(*)>1
    ) d
  ), duplicate_target as (
    select count(*) n from (
      select target_entity,target_record_id
      from public.kp_source_record_map group by 1,2 having count(*)>1
    ) d
  )
  select jsonb_build_object(
    'batch_id',p_batch_id,
    'creator_id',p_creator_id,
    'mapping_rows_expected',count(*),
    'mapping_rows_present',count(*) filter(where mapping_exists),
    'missing_mappings',count(*) filter(where not mapping_exists),
    'wrong_target_mappings',count(*) filter(where mapping_exists and not mapping_matches),
    'payload_hash_mismatches',count(*) filter(where mapping_exists and not mapping_payload_matches),
    'missing_target_rows',count(*) filter(where not target_exists),
    'target_content_mismatches',count(*) filter(where target_exists and not target_content_matches),
    'missing_private_detail_rows',count(*) filter(where not private_details_exist),
    'duplicate_source_mappings',(select n from duplicate_source),
    'duplicate_target_mappings',(select n from duplicate_target),
    'status',case when count(*) filter(where not mapping_exists or (mapping_exists and (not mapping_matches or not mapping_payload_matches))
      or not target_exists or (target_exists and not target_content_matches) or not private_details_exist)=0
      and (select n from duplicate_source)=0 and (select n from duplicate_target)=0
      then 'reconciled' else 'incomplete' end,
    'per_source_entity',(
      select coalesce(jsonb_agg(jsonb_build_object('source_entity',x.source_entity,'source_rows',x.source_rows,
        'expected_target_rows',x.expected_target_rows,'mapped_target_rows',x.mapped_target_rows)
        order by x.source_entity),'[]'::jsonb)
      from (select source_entity,count(distinct source_record_id) source_rows,count(*) expected_target_rows,
        count(*) filter(where mapping_exists and mapping_matches and mapping_payload_matches and target_exists) mapped_target_rows
        from inspected group by source_entity) x
    ),
    'rows',coalesce(jsonb_agg(jsonb_build_object(
      'source_entity',source_entity,'source_record_id',source_record_id,
      'target_entity',target_entity,'expected_target_record_id',target_record_id,
      'mapped_target_record_id',mapped_target_record_id,'mapped_batch_id',mapped_batch_id,
      'mapping_exists',mapping_exists,'mapping_matches',mapping_matches,'mapping_payload_matches',mapping_payload_matches,
      'target_exists',target_exists,'target_content_matches',target_content_matches,
      'private_details_exist',private_details_exist,
      'source_payload_sha256',source_payload_sha256,
      'mapped_payload_sha256',mapped_payload_sha256
    ) order by source_entity,source_record_id,target_entity),'[]'::jsonb)
  ) into v_manifest from inspected;

  return v_manifest;
end;
$$;
revoke all on function private.kp_legacy_shop_reconciliation_manifest(uuid,uuid) from public,anon,authenticated;
grant execute on function private.kp_legacy_shop_reconciliation_manifest(uuid,uuid) to service_role;


-- ============================================================================
-- Customer-safe order history
-- Source: supabase/review/20261215_kp_customer_order_history.review.sql
-- ============================================================================

-- KREATIVE POD customer-safe order history and verified legacy identity linking.
-- REVIEW ONLY. Apply after the foundation, onboarding, operations kernel and
-- typed legacy materializer. Does not expose raw customer, payment or address data.

create table if not exists private.kp_customer_identity_link_events (
  order_id uuid primary key references public.kp_orders(id) on delete restrict,
  customer_user_id uuid not null references auth.users(id) on delete restrict,
  verified_email_sha256 text not null check (verified_email_sha256 ~ '^[0-9a-f]{64}$'),
  match_method text not null check (match_method = 'exact_verified_email'),
  linked_at timestamptz not null default clock_timestamp()
);
revoke all on private.kp_customer_identity_link_events from public, anon, authenticated;
grant select, insert on private.kp_customer_identity_link_events to service_role;
drop trigger if exists kp_customer_identity_link_events_immutable
  on private.kp_customer_identity_link_events;
create trigger kp_customer_identity_link_events_immutable
before update or delete on private.kp_customer_identity_link_events
for each row execute function private.kp_stage1_reject_mutation();

create or replace function public.kp_get_customer_order_history(
  p_limit integer default 50
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_email text;
  v_email_confirmed_at timestamptz;
  v_linked integer := 0;
  v_orders jsonb := '[]'::jsonb;
begin
  if v_actor is null then
    raise exception 'authenticated customer session required' using errcode = '42501';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'history limit must be between 1 and 100' using errcode = '22023';
  end if;

  select lower(btrim(u.email)), u.email_confirmed_at
    into v_email, v_email_confirmed_at
  from auth.users u
  where u.id = v_actor;

  if v_email is null or v_email_confirmed_at is null then
    raise exception 'verified email address required for customer order history'
      using errcode = '42501';
  end if;

  -- Link only unclaimed legacy orders whose archived customer email exactly
  -- matches the caller's verified Auth email. Never match by name or phone.
  with linked_orders as (
    update public.kp_orders o
    set customer_user_id = v_actor
    from private.kp_legacy_order_private_details d
    where d.order_id = o.id
      and o.customer_user_id is null
      and lower(btrim(d.customer_email)) = v_email
    returning o.id
  )
  insert into private.kp_customer_identity_link_events(
    order_id,customer_user_id,verified_email_sha256,match_method
  )
  select id,v_actor,
    encode(extensions.digest(convert_to(v_email,'UTF8'),'sha256'),'hex'),
    'exact_verified_email'
  from linked_orders;
  get diagnostics v_linked = row_count;

  select coalesce(jsonb_agg(x.order_record order by x.created_at desc), '[]'::jsonb)
    into v_orders
  from (
    select o.created_at,
      jsonb_build_object(
        'order_id', o.id,
        'order_number', o.order_number,
        'currency', o.currency,
        'total_kes', o.total_kes,
        'payment_state', o.payment_state,
        'created_at', o.created_at,
        'legacy_import', exists (
          select 1 from public.kp_source_record_map sm
          where sm.target_entity = 'kp_orders'
            and sm.target_record_id = o.id
            and sm.source_system = 'timau_union_fc_shop'
        ),
        'creator_orders', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'creator_order_id', co.id,
              'creator_name', c.display_name,
              'creator_slug', c.slug,
              'status', co.status,
              'created_at', co.created_at,
              'items', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'title', oi.product_title_snapshot,
                    'quantity', oi.quantity,
                    'unit_price_kes', oi.unit_price_kes,
                    'line_total_kes', oi.unit_price_kes * oi.quantity
                  ) order by oi.created_at, oi.id
                )
                from public.kp_order_items oi
                where oi.creator_order_id = co.id
              ), '[]'::jsonb),
              'timeline', coalesce((
                select jsonb_agg(
                  jsonb_build_object(
                    'event', fe.event_type,
                    'occurred_at', fe.occurred_at
                  ) order by fe.occurred_at, fe.id
                )
                from public.kp_fulfilment_events fe
                where fe.creator_order_id = co.id
              ), '[]'::jsonb)
            ) order by c.display_name, co.created_at
          )
          from public.kp_creator_orders co
          join public.kp_creators c on c.id = co.creator_id
          where co.order_id = o.id
        ), '[]'::jsonb)
      ) as order_record
    from public.kp_orders o
    where o.customer_user_id = v_actor
    order by o.created_at desc, o.id
    limit p_limit
  ) x;

  return jsonb_build_object(
    'legacy_orders_linked', v_linked,
    'orders', v_orders
  );
end;
$$;

revoke all on function public.kp_get_customer_order_history(integer)
  from public, anon, service_role;
grant execute on function public.kp_get_customer_order_history(integer)
  to authenticated;

comment on function public.kp_get_customer_order_history(integer) is
  'Returns a bounded customer-safe order history. Links legacy orders only by exact match to the authenticated user''s verified email; excludes contact, delivery-address, payment-provider and internal evidence fields.';


-- ============================================================================
-- Inventory reservation expiry
-- Source: supabase/review/20261214_kp_reservation_expiry.review.sql
-- ============================================================================

-- KREATIVE POD — inventory reservation expiry worker
-- Review only; run after the operations kernel.

create or replace function private.kp_expire_inventory_reservations(p_now timestamptz default now())
returns integer
language plpgsql security definer set search_path = ''
as $$
declare v_res public.kp_inventory_reservations%rowtype; v_count integer := 0;
begin
  for v_res in
    select * from public.kp_inventory_reservations
    where state='held' and expires_at <= p_now
    order by product_id,id
    for update skip locked
  loop
    update public.kp_inventory
    set quantity_reserved=quantity_reserved-v_res.quantity,updated_at=p_now
    where product_id=v_res.product_id and quantity_reserved>=v_res.quantity;
    if not found then
      raise exception 'reservation expiry inventory invariant failed' using errcode='23514';
    end if;
    update public.kp_inventory_reservations
    set state='expired',released_at=p_now where id=v_res.id;
    insert into public.kp_inventory_events(
      product_id,event_type,quantity_delta,reference_type,reference_id,reason
    ) values (
      v_res.product_id,'release',-v_res.quantity,'order',v_res.order_id,'Checkout reservation expired'
    );
    v_count := v_count+1;
  end loop;
  return v_count;
end;
$$;
revoke all on function private.kp_expire_inventory_reservations(timestamptz) from public,anon,authenticated;
grant execute on function private.kp_expire_inventory_reservations(timestamptz) to service_role;

create or replace function public.kp_expire_inventory_reservations(p_now timestamptz default now())
returns integer
language sql security definer set search_path = ''
as $$ select private.kp_expire_inventory_reservations(p_now); $$;
revoke all on function public.kp_expire_inventory_reservations(timestamptz) from public,anon,authenticated;
grant execute on function public.kp_expire_inventory_reservations(timestamptz) to service_role;


-- ============================================================================
-- Production completion and creator earnings eligibility
-- Source: supabase/review/20261214_kp_production_completion_eligibility.review.sql
-- ============================================================================

-- KREATIVE POD — PRODUCTION COMPLETION RELEASES PAID CREATOR EARNINGS
-- Review only. Apply after the foundation, onboarding addendum and operations kernel.
-- Policy: verified payment + production marked complete + no active refund/dispute
-- or reconciliation hold makes the creator's sale earnings payout-eligible.
-- Customer delivery/collection is NOT a cashout prerequisite.

-- A monotonic identity disambiguates multiple clearance updates in one transaction,
-- where now() returns the same transaction timestamp for every row.
alter table public.kp_delivery_clearance_events
  add column if not exists event_sequence bigint generated by default as identity;
create unique index if not exists kp_delivery_clearance_event_sequence_uidx
  on public.kp_delivery_clearance_events(event_sequence);
alter table public.kp_ledger_state_events
  add column if not exists event_sequence bigint generated by default as identity;
create unique index if not exists kp_ledger_state_event_sequence_uidx
  on public.kp_ledger_state_events(event_sequence);

alter table public.kp_fulfilment_events
  drop constraint if exists kp_fulfilment_events_event_type_check;
alter table public.kp_fulfilment_events
  add constraint kp_fulfilment_events_event_type_check
  check (event_type in (
    'processing','production_completed','ready','dispatched',
    'delivery_confirmed','collection_confirmed','failed_delivery',
    'returned','cancelled'
  ));

create or replace function private.kp_mark_production_complete(
  p_creator_order_id uuid,
  p_actor_user_id uuid,
  p_reason text,
  p_evidence_reference text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_creator_order public.kp_creator_orders%rowtype;
  v_order public.kp_orders%rowtype;
  v_event_id uuid;
  v_ledger_count integer := 0;
  v_is_authorized boolean := false;
begin
  if p_creator_order_id is null or p_actor_user_id is null
     or nullif(btrim(p_reason),'') is null then
    raise exception 'creator order, actor and reason are required' using errcode='22023';
  end if;

  select * into strict v_creator_order
  from public.kp_creator_orders
  where id=p_creator_order_id
  for update;

  select * into strict v_order
  from public.kp_orders
  where id=v_creator_order.order_id
  for update;

  select exists (
    select 1 from public.kp_creator_members m
    where m.creator_id=v_creator_order.creator_id
      and m.user_id=p_actor_user_id
      and m.status='active'
      and m.membership_role in ('owner','manager','fulfilment')
  ) or exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id=p_actor_user_id
      and a.active=true
      and a.role in ('operations','superadmin')
  ) into v_is_authorized;

  if not v_is_authorized then
    raise exception 'actor is not authorized to complete this creator production' using errcode='42501';
  end if;

  if v_creator_order.status='ready' and exists (
    select 1 from public.kp_fulfilment_events
    where creator_order_id=p_creator_order_id and event_type='production_completed'
  ) then
    return jsonb_build_object('completed',true,'replayed',true,'creator_order_id',p_creator_order_id);
  end if;

  if v_creator_order.status not in ('processing','ready') then
    raise exception 'creator order must be processing before production can be completed' using errcode='55000';
  end if;

  if v_order.payment_state <> 'verified' then
    raise exception 'verified customer payment is required before production earnings can be released' using errcode='55000';
  end if;

  if exists (
    select 1
    from public.kp_delivery_clearance_events e
    where e.creator_order_id=p_creator_order_id
      and e.clearance_type in ('refund_dispute','reconciliation')
      and e.cleared=false
      and e.id = (
        select e2.id
        from public.kp_delivery_clearance_events e2
        where e2.creator_order_id=e.creator_order_id
          and e2.clearance_type=e.clearance_type
        order by e2.event_sequence desc
        limit 1
      )
  ) then
    raise exception 'active refund, dispute or reconciliation hold blocks cashout eligibility' using errcode='55000';
  end if;

  insert into public.kp_fulfilment_events(
    creator_order_id,event_type,actor_user_id,confirmation_source,
    evidence_reference,reason,occurred_at
  ) values (
    p_creator_order_id,'production_completed',p_actor_user_id,'operations',
    p_evidence_reference,btrim(p_reason),now()
  ) returning id into v_event_id;

  update public.kp_creator_orders
  set status='ready'
  where id=p_creator_order_id;

  insert into public.kp_ledger_state_events(
    ledger_entry_id,state,reason_code,reference_id,actor_user_id
  )
  select l.id,'available','production_completed',v_event_id,p_actor_user_id
  from public.kp_creator_ledger l
  join public.kp_order_items oi on oi.id=l.order_item_id
  where oi.creator_order_id=p_creator_order_id
    and l.entry_type='sale_pending'
    and l.eligibility_state='pending'
    and not exists (
      select 1 from public.kp_ledger_state_events prior
      where prior.ledger_entry_id=l.id
        and prior.event_sequence > 0
        and prior.state in ('held','available','allocated','paid','reversed')
    );

  get diagnostics v_ledger_count = row_count;
  return jsonb_build_object(
    'completed',true,'replayed',false,'creator_order_id',p_creator_order_id,
    'production_event_id',v_event_id,'ledger_entries_released',v_ledger_count
  );
end;
$$;

revoke all on function private.kp_mark_production_complete(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function private.kp_mark_production_complete(uuid,uuid,text,text)
  to service_role;

create or replace function public.kp_mark_production_complete(
  p_creator_order_id uuid,
  p_actor_user_id uuid,
  p_reason text,
  p_evidence_reference text default null
) returns jsonb
language sql
security definer
set search_path = ''
as $$
  select private.kp_mark_production_complete(
    p_creator_order_id,p_actor_user_id,p_reason,p_evidence_reference
  );
$$;
revoke all on function public.kp_mark_production_complete(uuid,uuid,text,text)
  from public,anon,authenticated;
grant execute on function public.kp_mark_production_complete(uuid,uuid,text,text)
  to service_role;

-- Read the latest append-only state event rather than mutating the immutable
-- ledger row. This keeps creator earnings summaries aligned with the event log.
create or replace view public.kp_creator_earnings_summary
with (security_invoker = true) as
with ledger_current as (
  select l.creator_id,l.amount_kes,
    coalesce(latest.state,l.eligibility_state) as eligibility_state
  from public.kp_creator_ledger l
  left join lateral (
    select e.state
    from public.kp_ledger_state_events e
    where e.ledger_entry_id=l.id
    order by e.event_sequence desc
    limit 1
  ) latest on true
)
select creator_id,
  coalesce(sum(amount_kes) filter (where eligibility_state='pending'),0)::bigint as pending_kes,
  coalesce(sum(amount_kes) filter (where eligibility_state='available'),0)::bigint as available_kes,
  coalesce(sum(amount_kes) filter (where eligibility_state='allocated'),0)::bigint as allocated_kes,
  coalesce(sum(amount_kes) filter (where eligibility_state='paid'),0)::bigint as paid_kes
from ledger_current
group by creator_id;


-- ============================================================================
-- Service-role RPC wrappers
-- Source: supabase/review/20261214_kp_service_rpc_wrappers.review.sql
-- ============================================================================

-- KREATIVE POD — service-role RPC surface for Edge Functions
-- No browser role may execute these wrappers.

create or replace function public.kp_create_checkout(
  p_items jsonb,p_customer_user_id uuid,p_customer_email text,
  p_scope_sha256 text,p_idempotency_key text,p_request_sha256 text
) returns jsonb
language sql security definer set search_path = ''
as $$
  select private.kp_create_checkout(
    p_items,p_customer_user_id,p_customer_email,
    p_scope_sha256,p_idempotency_key,p_request_sha256
  );
$$;
create or replace function public.kp_record_verified_payment(
  p_provider_event_id text,p_payload_sha256 text,p_provider_reference text,
  p_amount_kes bigint,p_currency text,p_state text,p_provider_verified_at timestamptz
) returns jsonb
language sql security definer set search_path = ''
as $$
  select private.kp_record_verified_payment(
    p_provider_event_id,p_payload_sha256,p_provider_reference,
    p_amount_kes,p_currency,p_state,p_provider_verified_at
  );
$$;
revoke all on function public.kp_create_checkout(jsonb,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function public.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public.kp_create_checkout(jsonb,uuid,text,text,text,text) to service_role;
grant execute on function public.kp_record_verified_payment(text,text,text,bigint,text,text,timestamptz) to service_role;


-- ============================================================================
-- Product media storage
-- Source: supabase/review/20261214_kp_product_media_storage.review.sql
-- ============================================================================

-- KREATIVE POD product media — review-only migration
-- NOT APPROVED / NOT EXECUTED. Depends on marketplace foundation and creator onboarding addendum.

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


-- ============================================================================
-- Creator share attribution
-- Source: supabase/review/20261214_kp_share_attribution.review.sql
-- ============================================================================

-- KREATIVE POD share attribution foundation — REVIEW ONLY
-- NOT APPROVED / NOT EXECUTED. Apply after the consolidated foundation and
-- operations kernel. No club-shop tables or data are referenced.

create table if not exists public.kp_product_share_links (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null,
  creator_id uuid not null,
  token_sha256 text not null unique check (token_sha256 ~ '^[0-9a-f]{64}$'),
  created_by uuid not null references auth.users(id) on delete restrict,
  label text,
  active boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  foreign key (product_id,creator_id)
    references public.kp_products(id,creator_id) on delete restrict,
  check (expires_at is null or expires_at > created_at),
  check ((active and revoked_at is null) or (not active)),
  unique (id,product_id,creator_id)
);
create index if not exists kp_product_share_links_product_idx
  on public.kp_product_share_links(product_id,created_at desc);
create index if not exists kp_product_share_links_creator_idx
  on public.kp_product_share_links(creator_id,created_at desc);

create table if not exists public.kp_product_engagement_events (
  id uuid primary key default gen_random_uuid(),
  share_link_id uuid not null references public.kp_product_share_links(id) on delete restrict,
  product_id uuid not null,
  creator_id uuid not null,
  event_type text not null check (event_type in (
    'share_opened','product_viewed','add_to_cart','checkout_started','purchase_attributed'
  )),
  event_key text not null unique,
  visitor_sha256 text check (visitor_sha256 is null or visitor_sha256 ~ '^[0-9a-f]{64}$'),
  order_id uuid references public.kp_orders(id) on delete restrict,
  occurred_at timestamptz not null default now(),
  foreign key (product_id,creator_id)
    references public.kp_products(id,creator_id) on delete restrict,
  foreign key (share_link_id,product_id,creator_id)
    references public.kp_product_share_links(id,product_id,creator_id) on delete restrict,
  check ((event_type = 'purchase_attributed' and order_id is not null)
      or (event_type <> 'purchase_attributed' and order_id is null))
);
create index if not exists kp_product_engagement_product_idx
  on public.kp_product_engagement_events(product_id,event_type,occurred_at desc);
create index if not exists kp_product_engagement_creator_idx
  on public.kp_product_engagement_events(creator_id,event_type,occurred_at desc);
create unique index if not exists kp_product_engagement_purchase_uidx
  on public.kp_product_engagement_events(order_id,share_link_id)
  where event_type='purchase_attributed';

-- Persist attribution only on the matching creator's matching purchased line.
-- A referral can never reassign another creator's product or earnings.
alter table public.kp_order_items
  add column if not exists share_link_id uuid references public.kp_product_share_links(id) on delete restrict,
  add column if not exists share_token_sha256 text
    check (share_token_sha256 is null or share_token_sha256 ~ '^[0-9a-f]{64}$');

create index if not exists kp_order_items_share_link_idx
  on public.kp_order_items(share_link_id) where share_link_id is not null;

alter table public.kp_product_share_links enable row level security;
alter table public.kp_product_engagement_events enable row level security;
revoke all privileges on public.kp_product_share_links,public.kp_product_engagement_events
  from public,anon,authenticated;
-- Only trusted Edge Function/service-role operations may create tokens or
-- record events. No visitor can query raw tokens, visitor hashes, or event rows.


-- ============================================================================
-- Checkout share attribution
-- Source: supabase/review/20261214_kp_share_checkout_attribution.review.sql
-- ============================================================================

-- KREATIVE POD — checkout-bound share attribution (REVIEW ONLY)
-- Apply after operations kernel and share attribution schema.
-- Does not change legacy club-shop checkout or production data.

create or replace function private.kp_attach_checkout_share_attribution(
  p_order_id uuid,
  p_items jsonb
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_item record;
  v_link public.kp_product_share_links%rowtype;
  v_attached integer := 0;
begin
  if p_order_id is null or p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) > 50 then
    raise exception 'invalid checkout attribution' using errcode='22023';
  end if;

  for v_item in
    select x.product_id, nullif(x.share_token,'') as share_token
    from jsonb_to_recordset(p_items) as x(product_id uuid, share_token text)
    order by x.product_id
  loop
    if v_item.share_token is not null and v_item.share_token ~ '^[0-9a-f]{64}$' then
      select * into v_link
      from public.kp_product_share_links
      where token_sha256=encode(sha256(convert_to(v_item.share_token,'UTF8')),'hex')
        and product_id=v_item.product_id
        and active=true
        and (expires_at is null or expires_at>now())
        and revoked_at is null
      for share;

      if found then
        update public.kp_order_items oi
        set share_link_id=v_link.id,
            share_token_sha256=v_link.token_sha256
        from public.kp_creator_orders co
        where oi.creator_order_id=co.id
          and co.order_id=p_order_id
          and oi.product_id=v_item.product_id
          and oi.creator_id=v_link.creator_id;

        if found then
          insert into public.kp_product_engagement_events(
            share_link_id,product_id,creator_id,event_type,event_key
          ) values (
            v_link.id,v_link.product_id,v_link.creator_id,'checkout_started',
            encode(sha256(convert_to(v_link.id::text||':'||p_order_id::text,'UTF8')),'hex')
          ) on conflict(event_key) do nothing;
          v_attached:=v_attached+1;
        end if;
      end if;
    end if;
  end loop;

  return jsonb_build_object('attributed_lines',v_attached);
end;
$$;

revoke all on function private.kp_attach_checkout_share_attribution(uuid,jsonb) from public,anon,authenticated;
grant execute on function private.kp_attach_checkout_share_attribution(uuid,jsonb) to service_role;

create or replace function private.kp_record_share_purchase_attribution()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_order_id uuid;
  v_item record;
begin
  if new.state <> 'verified' then return new; end if;
  select order_id into v_order_id from public.kp_payments where id=new.payment_id;
  if v_order_id is null then return new; end if;

  for v_item in
    select oi.id,oi.product_id,oi.creator_id,oi.share_link_id
    from public.kp_order_items oi
    join public.kp_creator_orders co on co.id=oi.creator_order_id
    where co.order_id=v_order_id and oi.share_link_id is not null
  loop
    insert into public.kp_product_engagement_events(
      share_link_id,product_id,creator_id,event_type,event_key,order_id
    ) values (
      v_item.share_link_id,v_item.product_id,v_item.creator_id,'purchase_attributed',
      encode(sha256(convert_to('purchase:'||v_item.id::text,'UTF8')),'hex'),
      v_order_id
    ) on conflict(event_key) do nothing;
  end loop;
  return new;
end;
$$;
revoke all on function private.kp_record_share_purchase_attribution() from public,anon,authenticated;
drop trigger if exists kp_payment_share_purchase_attribution on public.kp_payment_state_events;
create trigger kp_payment_share_purchase_attribution
after insert on public.kp_payment_state_events
for each row execute function private.kp_record_share_purchase_attribution();


-- ============================================================================
-- Verified purchase reviews
-- Source: supabase/review/20261214_kp_verified_reviews.review.sql
-- ============================================================================

-- KREATIVE POD verified reviews and privacy-safe public projections.
-- REVIEW ONLY. Apply after foundation, operations kernel and event guards.
-- No production database changes are made by this file.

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


-- ============================================================================
-- Product discovery metrics
-- Source: supabase/review/20261214_kp_product_discovery_metrics.review.sql
-- ============================================================================

-- KREATIVE POD discovery metrics: recorded engagement + verified net sales.
-- REVIEW ONLY. Requires share attribution and operations kernel SQL.
-- No client-supplied counters, synthetic sales, or production writes.

create or replace view public.kp_product_discovery_metrics
with (security_barrier=true) as
with latest_payment_state as (
  select distinct on (payment_id)
    payment_id,state,created_at
  from public.kp_payment_state_events
  order by payment_id,event_sequence desc
),
verified_order_lines as (
  select
    oi.product_id,
    oi.quantity,
    co.order_id,
    max(pse.created_at) as verified_at
  from public.kp_order_items oi
  join public.kp_creator_orders co on co.id=oi.creator_order_id
  join public.kp_payments p on p.order_id=co.order_id
  join latest_payment_state lps on lps.payment_id=p.id and lps.state='verified'
  join public.kp_payment_state_events pse
    on pse.payment_id=p.id and pse.state='verified'
  group by oi.id,oi.product_id,oi.quantity,co.order_id
),
sales_metrics as (
  select
    product_id,
    coalesce(sum(quantity) filter (where verified_at >= now()-interval '7 days'),0)::bigint as net_units_7d,
    coalesce(sum(quantity) filter (where verified_at >= now()-interval '30 days'),0)::bigint as net_units_30d,
    count(distinct order_id) filter (where verified_at >= now()-interval '30 days')::bigint as net_orders_30d,
    coalesce(sum(quantity),0)::bigint as net_units_all_time
  from verified_order_lines
  group by product_id
),
engagement_metrics as (
  select
    product_id,
    count(distinct visitor_sha256) filter (
      where event_type in ('share_opened','product_viewed')
        and occurred_at >= now()-interval '7 days'
    )::bigint as engaged_visitors_7d,
    count(distinct visitor_sha256) filter (
      where event_type in ('share_opened','product_viewed')
        and occurred_at >= now()-interval '30 days'
    )::bigint as engaged_visitors_30d,
    count(distinct visitor_sha256) filter (
      where event_type='add_to_cart'
        and occurred_at >= now()-interval '30 days'
    )::bigint as cart_visitors_30d,
    count(*) filter (
      where event_type='purchase_attributed'
        and occurred_at >= now()-interval '30 days'
    )::bigint as attributed_orders_30d
  from public.kp_product_engagement_events
  where occurred_at >= now()-interval '30 days'
  group by product_id
)
select
  p.id as product_id,
  coalesce(e.engaged_visitors_7d,0)::bigint as engaged_visitors_7d,
  coalesce(e.engaged_visitors_30d,0)::bigint as engaged_visitors_30d,
  coalesce(e.cart_visitors_30d,0)::bigint as cart_visitors_30d,
  coalesce(s.net_units_7d,0)::bigint as net_units_7d,
  coalesce(s.net_units_30d,0)::bigint as net_units_30d,
  coalesce(s.net_orders_30d,0)::bigint as net_orders_30d,
  coalesce(s.net_units_all_time,0)::bigint as net_units_all_time,
  coalesce(e.attributed_orders_30d,0)::bigint as attributed_orders_30d,
  (
    coalesce(e.engaged_visitors_30d,0)*1
    + coalesce(e.cart_visitors_30d,0)*4
    + coalesce(s.net_orders_30d,0)*8
  )::bigint as popularity_score_30d
from public.kp_products p
left join engagement_metrics e on e.product_id=p.id
left join sales_metrics s on s.product_id=p.id;

revoke all on public.kp_product_discovery_metrics from public,anon,authenticated;
grant select on public.kp_product_discovery_metrics to anon,authenticated;


-- ============================================================================
-- Authenticated creator workspace read API
-- Source: supabase/review/20261215_kp_creator_workspace_read_api.review.sql
-- ============================================================================

-- KREATIVE POD — authenticated creator workspace read API
-- REVIEW ONLY. Apply after the foundation, operations, production eligibility,
-- payout structures and product discovery metrics. No production changes.
-- The caller supplies no creator ID: every result is derived from auth.uid()
-- and active kp_creator_members rows. Customer email/address/payment evidence
-- and cross-creator parent-order data are never returned.

create or replace function public.kp_get_creator_workspace()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_creators jsonb;
begin
  if v_actor is null then
    raise exception 'authenticated creator session required'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'creator_id', c.id,
      'slug', c.slug,
      'display_name', c.display_name,
      'membership_role', m.membership_role,
      'financial_access', (m.membership_role in ('owner','manager')),
      'overview', jsonb_build_object(
        'paid_sales_kes', case when m.membership_role in ('owner','manager') then coalesce((
          select sum(oi.unit_price_kes * oi.quantity)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          join public.kp_order_items oi on oi.creator_order_id = co.id
          where co.creator_id = c.id
        ),0)::bigint else null end,
        'paid_orders', case when m.membership_role in ('owner','manager') then (
          select count(distinct co.id)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          where co.creator_id = c.id
        ) else null end,
        'units_sold', case when m.membership_role in ('owner','manager') then coalesce((
          select sum(oi.quantity)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          join public.kp_payments pay on pay.order_id = o.id
          join lateral (
            select pse.state from public.kp_payment_state_events pse
            where pse.payment_id = pay.id
            order by pse.event_sequence desc limit 1
          ) latest_payment on latest_payment.state = 'verified'
          join public.kp_order_items oi on oi.creator_order_id = co.id
          where co.creator_id = c.id
        ),0)::bigint else null end,
        'orders_to_fulfil', (
          select count(*)
          from public.kp_creator_orders co
          join public.kp_orders o on o.id = co.order_id
          where co.creator_id = c.id
            and o.payment_state = 'verified'
            and co.status in ('processing','awaiting_payment','exception')
        )
      ),
      'earnings', case when m.membership_role in ('owner','manager') then jsonb_build_object(
        'pending_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'pending'
        ),0)::bigint,
        'available_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'available'
        ),0)::bigint,
        'allocated_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'allocated'
        ),0)::bigint,
        'paid_kes', coalesce((
          select sum(l.amount_kes)
          from public.kp_creator_ledger l
          left join lateral (
            select e.state from public.kp_ledger_state_events e
            where e.ledger_entry_id = l.id
            order by e.event_sequence desc limit 1
          ) latest on true
          where l.creator_id = c.id
            and coalesce(latest.state,l.eligibility_state) = 'paid'
        ),0)::bigint
      ) else null end,
      'sales', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(s.row_data order by s.created_at desc)
        from (
          select o.created_at,
            jsonb_build_object(
              'order_id', o.id,
              'order_number', o.order_number,
              'created_at', o.created_at,
              'payment_state', o.payment_state,
              'item_id', oi.id,
              'product_id', oi.product_id,
              'title', oi.product_title_snapshot,
              'sku', oi.sku_snapshot,
              'quantity', oi.quantity,
              'gross_kes', oi.unit_price_kes * oi.quantity,
              'commission_kes', round(
                oi.unit_price_kes * oi.quantity * oi.commission_bps_snapshot / 10000.0
              )::bigint,
              'ledger_entries', coalesce((
                select jsonb_agg(jsonb_build_object(
                  'entry_type', l.entry_type,
                  'amount_kes', l.amount_kes,
                  'eligibility_state', coalesce(latest.state,l.eligibility_state),
                  'created_at', l.created_at
                ) order by l.created_at,l.id)
                from public.kp_creator_ledger l
                left join lateral (
                  select e.state from public.kp_ledger_state_events e
                  where e.ledger_entry_id=l.id
                  order by e.event_sequence desc limit 1
                ) latest on true
                where l.order_item_id=oi.id and l.creator_id=c.id
              ),'[]'::jsonb)
            ) as row_data
          from public.kp_creator_orders co
          join public.kp_orders o on o.id=co.order_id
          join public.kp_order_items oi on oi.creator_order_id=co.id
          where co.creator_id=c.id and o.payment_state='verified'
          order by o.created_at desc,oi.created_at desc
          limit 250
        ) s
      ),'[]'::jsonb) else null end,
      'orders', coalesce((
        select jsonb_agg(x.order_data order by x.created_at desc)
        from (
          select co.created_at,
            jsonb_build_object(
              'creator_order_id',co.id,
              'order_number',o.order_number,
              'payment_state',o.payment_state,
              'status',co.status,
              'created_at',co.created_at,
              'items',coalesce((
                select jsonb_agg(jsonb_build_object(
                  'item_id',oi.id,'product_id',oi.product_id,
                  'title',oi.product_title_snapshot,'sku',oi.sku_snapshot,
                  'quantity',oi.quantity,'unit_price_kes',oi.unit_price_kes
                ) order by oi.created_at,oi.id)
                from public.kp_order_items oi
                where oi.creator_order_id=co.id and oi.creator_id=c.id
              ),'[]'::jsonb),
              'timeline',coalesce((
                select jsonb_agg(jsonb_build_object(
                  'event',fe.event_type,'occurred_at',fe.occurred_at,
                  'reason',fe.reason,'confirmation_source',fe.confirmation_source
                ) order by fe.occurred_at,fe.id)
                from public.kp_fulfilment_events fe
                where fe.creator_order_id=co.id
              ),'[]'::jsonb)
            ) as order_data
          from public.kp_creator_orders co
          join public.kp_orders o on o.id=co.order_id
          where co.creator_id=c.id
          order by co.created_at desc,co.id
          limit 100
        ) x
      ),'[]'::jsonb),
      'payouts', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(jsonb_build_object(
          'payout_item_id',pi.id,
          'batch_id',b.id,
          'payout_date',b.payout_date,
          'cutoff_at',b.cutoff_at,
          'batch_state',b.state,
          'amount_kes',pi.amount_kes,
          'created_at',pi.created_at
        ) order by b.payout_date desc,pi.created_at desc)
        from public.kp_payout_items pi
        join public.kp_payout_batches b on b.id=pi.batch_id
        where pi.creator_id=c.id
      ),'[]'::jsonb) else null end,
      'performance', case when m.membership_role in ('owner','manager') then coalesce((
        select jsonb_agg(jsonb_build_object(
          'product_id',p.id,
          'title',p.title,
          'views_7d',dm.engaged_visitors_7d,
          'views_30d',dm.engaged_visitors_30d,
          'cart_visitors_30d',dm.cart_visitors_30d,
          'units_7d',dm.net_units_7d,
          'units_30d',dm.net_units_30d,
          'orders_30d',dm.net_orders_30d,
          'units_all_time',dm.net_units_all_time,
          'attributed_orders_30d',dm.attributed_orders_30d
        ) order by dm.popularity_score_30d desc,p.title)
        from public.kp_products p
        join public.kp_product_discovery_metrics dm on dm.product_id=p.id
        where p.creator_id=c.id
      ),'[]'::jsonb) else null end
    ) order by c.display_name
  ),'[]'::jsonb)
  into v_creators
  from public.kp_creator_members m
  join public.kp_creators c on c.id=m.creator_id
  where m.user_id=v_actor and m.status='active';

  return jsonb_build_object(
    'authenticated_user_id',v_actor,
    'creators',v_creators,
    'generated_at',clock_timestamp()
  );
end;
$$;

revoke all on function public.kp_get_creator_workspace() from public,anon,authenticated;
grant execute on function public.kp_get_creator_workspace() to authenticated;
comment on function public.kp_get_creator_workspace() is
  'Creator-scoped workspace projection. Creator identity is derived only from auth.uid() and active kp_creator_members; never accepts a client creator ID. Excludes customer contact/address and payment-provider secrets.';


commit;
