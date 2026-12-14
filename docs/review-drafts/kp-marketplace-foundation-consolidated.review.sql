-- KREATIVE POD — CONSOLIDATED FOUNDATION REVIEW CANDIDATE
-- Status: NOT APPROVED / NOT VALIDATED / DO NOT EXECUTE.
-- Target: dedicated kp_* marketplace namespace in the Timau Union FC Supabase project.
-- This file consolidates the former foundation + hardening drafts in dependency order.
-- No production SQL has been executed. This file is a review artifact only.
--
-- Added in this revision: trusted superadmin creator-owner provisioning, immutable
-- migration provenance maps, batch/row audit records and migration safety contracts.
-- Release blockers remain: no PostgreSQL parser/test execution; no transactional
-- checkout/payment/webhook/inventory/fulfilment/ledger/payout/review operations;
-- no public-safe catalogue/review projection; no customer-safe order projection;
-- no storage policy; no isolated validation or complete role/grant audit.
-- Do not treat successful static inspection as migration validation.
--
-- Existing club shop objects are explicitly out of scope. All privilege changes
-- below name kp_* relations only. Do not add schema-wide grants/revokes.
--
begin;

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



-- Checkout coordination primitives. State changes are server-only and
-- transactionally coordinated with orders, reservations, payments and ledger.
create table if not exists public.kp_checkout_idempotency (
  id uuid primary key default gen_random_uuid(),
  scope_sha256 text not null check (scope_sha256 ~ '^[0-9a-f]{64}
-- Private operational records: no browser table grants or client RLS policies.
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

-- Batch metadata and sanitized outcomes only; never store raw customer/provider payloads.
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

-- Text source IDs support UUID and integer legacy primary keys. Unique keys make
-- retries deterministic; SHA-256 identifies the exact source snapshot row.
create table if not exists public.kp_source_record_map (
  id uuid primary key default gen_random_uuid(),
  source_system text not null check (source_system in ('timau_union_fc_shop')),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  target_entity text not null check (target_entity in (
    'kp_products','kp_inventory','kp_orders','kp_order_items','kp_payments',
    'kp_inventory_events','kp_fulfilment_events','kp_creator_orders'
  )),
  target_record_id uuid not null,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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
    'kp_payout_transfers','kp_product_reviews','kp_delivery_confirmations',
    'kp_creator_verifications','kp_creator_provisioning_events','kp_migration_batches',
    'kp_source_record_map','kp_migration_row_results','kp_checkout_idempotency',
    'kp_inventory_reservations','kp_marketplace_outbox'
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
    'kp_webhook_events','kp_creator_ledger','kp_payout_items','kp_creator_verifications',
    'kp_delivery_confirmations','kp_creator_provisioning_events',
    'kp_source_record_map','kp_migration_row_results'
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
-- Provisioning primitives are not a complete operator workflow. Marketplace admin
-- bootstrap, independent evidence review, operational RPCs and Edge Functions remain.
),
  source_updated_at timestamptz,
  imported_at timestamptz not null default now(),
  unique (source_system, source_entity, source_record_id, target_entity),
  unique (target_entity, target_record_id)
);
create index if not exists kp_source_record_map_batch_idx
  on public.kp_source_record_map(batch_id, source_entity);

create table if not exists public.kp_migration_row_results (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_entity text not null,
  source_record_id text not null,
  outcome text not null check (outcome in ('preview_insert','inserted','already_mapped','conflict','skipped','error')),
  target_entity text,
  target_record_id uuid,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
),
  issue_code text,
  sanitized_details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (batch_id, source_entity, source_record_id)
);
create index if not exists kp_migration_row_results_batch_idx
  on public.kp_migration_row_results(batch_id, outcome);

-- A superadmin attests the evidence and binds an existing Auth account. The
-- creator stays pending until separately activated after catalogue review.
create or replace function private.kp_provision_creator_owner(
  p_slug text, p_display_name text, p_owner_user_id uuid,
  p_verification_method text, p_evidence_reference text, p_reason text
) returns uuid
language plpgsql security definer set search_path = ''
as $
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
$;

create or replace function private.kp_activate_verified_creator(
  p_creator_id uuid, p_reason text
) returns void
language plpgsql security definer set search_path = ''
as $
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
$;

revoke all on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) from public, anon;
revoke all on function private.kp_activate_verified_creator(uuid,text) from public, anon;
grant execute on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) to authenticated;
grant execute on function private.kp_activate_verified_creator(uuid,text) to authenticated;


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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
),
  idempotency_key text not null,
  request_sha256 text not null check (request_sha256 ~ '^[0-9a-f]{64}
-- Private operational records: no browser table grants or client RLS policies.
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

-- Batch metadata and sanitized outcomes only; never store raw customer/provider payloads.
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

-- Text source IDs support UUID and integer legacy primary keys. Unique keys make
-- retries deterministic; SHA-256 identifies the exact source snapshot row.
create table if not exists public.kp_source_record_map (
  id uuid primary key default gen_random_uuid(),
  source_system text not null check (source_system in ('timau_union_fc_shop')),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  target_entity text not null check (target_entity in (
    'kp_products','kp_inventory','kp_orders','kp_order_items','kp_payments',
    'kp_inventory_events','kp_fulfilment_events','kp_creator_orders'
  )),
  target_record_id uuid not null,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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
    'kp_payout_transfers','kp_product_reviews','kp_delivery_confirmations',
    'kp_creator_verifications','kp_creator_provisioning_events','kp_migration_batches',
    'kp_source_record_map','kp_migration_row_results'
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
    'kp_webhook_events','kp_creator_ledger','kp_payout_items','kp_creator_verifications',
    'kp_delivery_confirmations','kp_creator_provisioning_events',
    'kp_source_record_map','kp_migration_row_results'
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
-- Provisioning primitives are not a complete operator workflow. Marketplace admin
-- bootstrap, independent evidence review, operational RPCs and Edge Functions remain.
),
  source_updated_at timestamptz,
  imported_at timestamptz not null default now(),
  unique (source_system, source_entity, source_record_id, target_entity),
  unique (target_entity, target_record_id)
);
create index if not exists kp_source_record_map_batch_idx
  on public.kp_source_record_map(batch_id, source_entity);

create table if not exists public.kp_migration_row_results (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_entity text not null,
  source_record_id text not null,
  outcome text not null check (outcome in ('preview_insert','inserted','already_mapped','conflict','skipped','error')),
  target_entity text,
  target_record_id uuid,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
),
  issue_code text,
  sanitized_details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (batch_id, source_entity, source_record_id)
);
create index if not exists kp_migration_row_results_batch_idx
  on public.kp_migration_row_results(batch_id, outcome);

-- A superadmin attests the evidence and binds an existing Auth account. The
-- creator stays pending until separately activated after catalogue review.
create or replace function private.kp_provision_creator_owner(
  p_slug text, p_display_name text, p_owner_user_id uuid,
  p_verification_method text, p_evidence_reference text, p_reason text
) returns uuid
language plpgsql security definer set search_path = ''
as $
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
$;

create or replace function private.kp_activate_verified_creator(
  p_creator_id uuid, p_reason text
) returns void
language plpgsql security definer set search_path = ''
as $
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
$;

revoke all on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) from public, anon;
revoke all on function private.kp_activate_verified_creator(uuid,text) from public, anon;
grant execute on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) to authenticated;
grant execute on function private.kp_activate_verified_creator(uuid,text) to authenticated;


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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
),
  order_id uuid references public.kp_orders(id) on delete restrict,
  state text not null default 'started' check (state in ('started','completed','failed')),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  unique (scope_sha256, idempotency_key),
  check ((state = 'completed' and order_id is not null and completed_at is not null)
      or state <> 'completed')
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
  check ((state = 'committed' and committed_at is not null)
      or state <> 'committed')
);
create index if not exists kp_inventory_reservations_expiry_idx
  on public.kp_inventory_reservations(state, expires_at);

-- Transactional outbox: only opaque aggregate IDs and non-sensitive event metadata.
-- Delivery workers must load any required customer data through guarded server paths.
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

-- ===== TRUSTED CREATOR ONBOARDING + LEGACY SOURCE PROVENANCE =====
-- Private operational records: no browser table grants or client RLS policies.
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

-- Batch metadata and sanitized outcomes only; never store raw customer/provider payloads.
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

-- Text source IDs support UUID and integer legacy primary keys. Unique keys make
-- retries deterministic; SHA-256 identifies the exact source snapshot row.
create table if not exists public.kp_source_record_map (
  id uuid primary key default gen_random_uuid(),
  source_system text not null check (source_system in ('timau_union_fc_shop')),
  source_entity text not null check (source_entity in (
    'shop_products','shop_orders','shop_order_items','shop_payments',
    'shop_stock_movements','shop_fulfillment_events'
  )),
  source_record_id text not null,
  target_entity text not null check (target_entity in (
    'kp_products','kp_inventory','kp_orders','kp_order_items','kp_payments',
    'kp_inventory_events','kp_fulfilment_events','kp_creator_orders'
  )),
  target_record_id uuid not null,
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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
    'kp_payout_transfers','kp_product_reviews','kp_delivery_confirmations',
    'kp_creator_verifications','kp_creator_provisioning_events','kp_migration_batches',
    'kp_source_record_map','kp_migration_row_results'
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
    'kp_webhook_events','kp_creator_ledger','kp_payout_items','kp_creator_verifications',
    'kp_delivery_confirmations','kp_creator_provisioning_events',
    'kp_source_record_map','kp_migration_row_results'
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
-- Provisioning primitives are not a complete operator workflow. Marketplace admin
-- bootstrap, independent evidence review, operational RPCs and Edge Functions remain.
),
  source_updated_at timestamptz,
  imported_at timestamptz not null default now(),
  unique (source_system, source_entity, source_record_id, target_entity),
  unique (target_entity, target_record_id)
);
create index if not exists kp_source_record_map_batch_idx
  on public.kp_source_record_map(batch_id, source_entity);

create table if not exists public.kp_migration_row_results (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.kp_migration_batches(id) on delete restrict,
  source_entity text not null,
  source_record_id text not null,
  outcome text not null check (outcome in ('preview_insert','inserted','already_mapped','conflict','skipped','error')),
  target_entity text,
  target_record_id uuid,
  source_payload_sha256 text not null check (source_payload_sha256 ~ '^[0-9a-f]{64}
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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
),
  issue_code text,
  sanitized_details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (batch_id, source_entity, source_record_id)
);
create index if not exists kp_migration_row_results_batch_idx
  on public.kp_migration_row_results(batch_id, outcome);

-- A superadmin attests the evidence and binds an existing Auth account. The
-- creator stays pending until separately activated after catalogue review.
create or replace function private.kp_provision_creator_owner(
  p_slug text, p_display_name text, p_owner_user_id uuid,
  p_verification_method text, p_evidence_reference text, p_reason text
) returns uuid
language plpgsql security definer set search_path = ''
as $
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
$;

create or replace function private.kp_activate_verified_creator(
  p_creator_id uuid, p_reason text
) returns void
language plpgsql security definer set search_path = ''
as $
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
$;

revoke all on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) from public, anon;
revoke all on function private.kp_activate_verified_creator(uuid,text) from public, anon;
grant execute on function private.kp_provision_creator_owner(text,text,uuid,text,text,text) to authenticated;
grant execute on function private.kp_activate_verified_creator(uuid,text) to authenticated;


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

commit;

-- END OF REVIEW CANDIDATE. This is not yet a complete application migration.
