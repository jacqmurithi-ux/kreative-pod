-- KREATIVE POD foundation hardening addendum — REVIEW DRAFT ONLY.
-- Intended to follow first-kp-marketplace-foundation.sql in an isolated database.
-- NOT a deployable migration. No production execution has occurred.
-- This addendum deliberately closes direct-client write paths until guarded
-- server-side procedures are implemented and tested.

begin;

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

commit;

-- Remaining required before this can be a production migration:
-- 1. Replace product direct writes with audited, guarded procedures for all allowed states.
-- 2. Add customer-safe order projection and public catalogue projection, with grants.
-- 3. Implement payment/webhook, stock, fulfilment, ledger and payout transactions.
-- 4. Add creator-specific payout summary without exposing other creator data.
-- 5. Implement secure review submission/moderation procedures and public-safe aggregates.
-- 6. Review role grants, trigger ownership, RLS policies and all SECURITY DEFINER paths.
-- 7. Execute migration and full tests only in isolated free test environment.
