-- KREATIVE POD share attribution foundation — REVIEW ONLY
-- NOT APPROVED / NOT EXECUTED. Apply after the consolidated foundation and
-- operations kernel. No club-shop tables or data are referenced.

begin;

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

commit;
