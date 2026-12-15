-- KREATIVE POD — STAGE 1 FOUNDATION ADDENDUM
-- Status: REVIEW ONLY / NOT VALIDATED / DO NOT EXECUTE IN PRODUCTION.
-- Apply order for isolated testing only:
--   1) kp-marketplace-foundation-consolidated.review.sql
--   2) this addendum
-- This file depends on the base kp_* tables and private helper schema.
-- It does not alter shop_* tables, club-shop, Auth users, donations or Paystack.

begin;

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
  variant_id uuid not null references public.kp_product_variants(id) on delete restrict,
  quantity integer not null check (quantity > 0),
  state text not null default 'held' check (state in ('held','committed','released','expired')),
  expires_at timestamptz not null,
  committed_at timestamptz,
  released_at timestamptz,
  created_at timestamptz not null default now(),
  unique (order_id, variant_id),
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
    'kp_products','kp_variant_inventory','kp_orders','kp_creator_orders','kp_order_items',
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

commit;

-- END: review-only addendum. Transactional checkout/payment/fulfilment/ledger
-- procedures, import worker, safe projections, admin bootstrap and tests remain.
