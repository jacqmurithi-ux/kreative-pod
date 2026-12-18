-- Synthetic local-only fixture matching the inspected production creator/catalogue contracts.
-- Never run this fixture against the connected production project.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
create schema private;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;

create table public.kp_creators(
 id uuid primary key,slug text not null unique,display_name text not null,bio text,status text not null,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create table public.kp_creator_members(
 creator_id uuid not null references public.kp_creators(id),user_id uuid not null references auth.users(id),
 membership_role text not null,status text not null,created_at timestamptz not null default now(),
 primary key(creator_id,user_id)
);
create table public.kp_products(
 id uuid primary key,creator_id uuid not null references public.kp_creators(id),category_id uuid,
 title text not null,slug text not null,description text not null,price_kes bigint not null,
 status text not null,condition text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 unique(id,creator_id),unique(creator_id,slug)
);
create table public.kp_product_variants(
 id uuid primary key,product_id uuid not null,creator_id uuid not null,sku text,size_label text,color_label text,
 attributes jsonb not null default '{}'::jsonb,price_override_kes bigint,created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,product_id,creator_id),
 foreign key(product_id,creator_id) references public.kp_products(id,creator_id)
);
create table public.kp_variant_inventory(
 variant_id uuid primary key references public.kp_product_variants(id),
 quantity_on_hand integer not null check(quantity_on_hand>=0),
 quantity_reserved integer not null check(quantity_reserved>=0 and quantity_reserved<=quantity_on_hand),
 updated_at timestamptz not null default now()
);
create table private.kp_marketplace_admins(user_id uuid primary key references auth.users(id),role text not null,active boolean not null default true,created_at timestamptz not null default now(),created_by uuid);
create table private.kp_marketplace_audit(id uuid primary key default gen_random_uuid(),actor_user_id uuid,action text not null,entity_type text not null,entity_id uuid,details jsonb not null default '{}'::jsonb,created_at timestamptz not null default now());
create table private.kp_inventory_events(id uuid primary key default gen_random_uuid(),variant_id uuid not null references public.kp_product_variants(id),event_type text not null check(event_type in ('opening','restock','reserve','release','sale','adjustment','return')),quantity_delta integer not null,reference_type text,reference_id uuid,actor_user_id uuid references auth.users(id),reason text,created_at timestamptz not null default now());
create function private.kp_is_creator_member(p_creator_id uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.kp_creator_members m where m.creator_id=p_creator_id and m.user_id=auth.uid() and m.status='active')
$$;
create function private.kp_is_marketplace_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.kp_marketplace_admins a where a.user_id=auth.uid() and a.active)
$$;
