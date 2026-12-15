-- KREATIVE POD — Open creator applications (Stage 1)
-- REVIEW ONLY. This file is not a production migration and must not be executed
-- until the consolidated foundation and Supabase security review are complete.
-- Requires public.kp_marketplace_admins and auth.users from the base foundation.

begin;

create table if not exists public.kp_creator_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_user_id uuid not null references auth.users(id) on delete restrict,
  display_name text not null check (char_length(btrim(display_name)) between 2 and 100),
  business_name text check (business_name is null or char_length(btrim(business_name)) <= 120),
  category text not null check (char_length(btrim(category)) between 2 and 80),
  bio text not null check (char_length(btrim(bio)) between 20 and 1200),
  public_link text check (public_link is null or char_length(public_link) <= 500),
  location_label text check (location_label is null or char_length(location_label) <= 120),
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','withdrawn')),
  reviewer_user_id uuid references auth.users(id) on delete restrict,
  reviewer_note text check (reviewer_note is null or char_length(reviewer_note) <= 1000),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (applicant_user_id),
  check (
    (status in ('submitted','under_review') and reviewer_user_id is null and reviewed_at is null)
    or status in ('approved','rejected','withdrawn')
    or (status = 'under_review' and reviewer_user_id is not null and reviewed_at is not null)
  )
);

create index if not exists kp_creator_applications_review_idx
  on public.kp_creator_applications(status, created_at);

alter table public.kp_creator_applications enable row level security;
revoke all on public.kp_creator_applications from anon, authenticated;
grant select, insert on public.kp_creator_applications to authenticated;

create policy kp_creator_applications_applicant_read
  on public.kp_creator_applications for select to authenticated
  using (applicant_user_id = (select auth.uid()));

create policy kp_creator_applications_admin_read
  on public.kp_creator_applications for select to authenticated
  using (exists (
    select 1 from public.kp_marketplace_admins a
    where a.user_id = (select auth.uid()) and a.active
  ));

create policy kp_creator_applications_applicant_insert
  on public.kp_creator_applications for insert to authenticated
  with check (
    applicant_user_id = (select auth.uid())
    and status = 'submitted'
    and reviewer_user_id is null
    and reviewer_note is null
    and reviewed_at is null
  );

-- No UPDATE or DELETE policy is intentionally provided. Review decisions and
-- creator provisioning must be handled by separately audited admin RPCs.
commit;
