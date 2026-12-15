-- KREATIVE POD — Open creator applications (Stage 1)
-- REVIEW ONLY. Not a production migration. Execute only after foundation approval.
-- Applicant data is private to its owner; reviewer notes are isolated in private schema.

begin;

create schema if not exists private;

create table if not exists public.kp_creator_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_user_id uuid not null references auth.users(id) on delete restrict,
  display_name text not null check (char_length(btrim(display_name)) between 2 and 100),
  business_name text check (business_name is null or char_length(btrim(business_name)) <= 120),
  category text not null check (char_length(btrim(category)) between 2 and 80),
  bio text not null check (char_length(btrim(bio)) between 20 and 1200),
  public_link text check (public_link is null or char_length(public_link) <= 500),
  location_label text check (location_label is null or char_length(btrim(location_label)) <= 120),
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','withdrawn')),
  reviewer_user_id uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (applicant_user_id),
  check (
    (status = 'submitted' and reviewer_user_id is null and reviewed_at is null)
    or (status in ('under_review','approved','rejected','withdrawn')
        and reviewer_user_id is not null and reviewed_at is not null)
  )
);

-- Private reviewer notes are never exposed through the applicant-facing Data API.
create table if not exists private.kp_creator_application_notes (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.kp_creator_applications(id) on delete restrict,
  reviewer_user_id uuid not null references auth.users(id) on delete restrict,
  note text not null check (char_length(btrim(note)) between 1 and 2000),
  created_at timestamptz not null default now()
);

create index if not exists kp_creator_applications_review_idx
  on public.kp_creator_applications(status, created_at);

alter table public.kp_creator_applications enable row level security;
alter table private.kp_creator_application_notes enable row level security;
revoke all on public.kp_creator_applications from anon, authenticated;
revoke all on private.kp_creator_application_notes from public, anon, authenticated;
grant select on public.kp_creator_applications to authenticated;
grant insert (
  applicant_user_id, display_name, business_name, category, bio, public_link, location_label
) on public.kp_creator_applications to authenticated;

create policy kp_creator_applications_applicant_read
  on public.kp_creator_applications for select to authenticated
  using (applicant_user_id = (select auth.uid()));

create policy kp_creator_applications_admin_read
  on public.kp_creator_applications for select to authenticated
  using ((select private.kp_is_marketplace_admin()));

create policy kp_creator_applications_applicant_insert
  on public.kp_creator_applications for insert to authenticated
  with check (
    applicant_user_id = (select auth.uid())
    and status = 'submitted'
    and reviewer_user_id is null
    and reviewed_at is null
  );

-- No applicant UPDATE/DELETE path. Admin review/provisioning requires a separate
-- audited RPC; this review artifact intentionally does not grant that capability.
commit;
