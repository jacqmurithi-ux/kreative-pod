-- Creator application RLS and privilege tests.
-- Run after the foundation and creator-applications review SQL in an isolated DB.

begin;

insert into auth.users(id,email) values
 ('10000000-0000-4000-8000-000000000001','applicant-one@example.test'),
 ('10000000-0000-4000-8000-000000000002','applicant-two@example.test'),
 ('10000000-0000-4000-8000-000000000003','market-admin@example.test')
on conflict (id) do nothing;

insert into public.kp_marketplace_admins(user_id,role,active)
values ('10000000-0000-4000-8000-000000000003','superadmin',true)
on conflict (user_id) do update set active=true;

set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);

insert into public.kp_creator_applications
 (applicant_user_id,display_name,category,bio)
values
 ('10000000-0000-4000-8000-000000000001','Applicant One','Art & crafts','A creator making original handcrafted products.');

do $$
begin
  if (select count(*) from public.kp_creator_applications) <> 1 then
    raise exception 'Applicant must read their own application';
  end if;
  if has_table_privilege('authenticated','public.kp_creator_applications','UPDATE')
     or has_table_privilege('authenticated','public.kp_creator_applications','DELETE') then
    raise exception 'Applicants must not have UPDATE or DELETE privileges';
  end if;
  if has_table_privilege('authenticated','private.kp_creator_application_notes','SELECT') then
    raise exception 'Applicants must not read private reviewer notes';
  end if;
end $$;

-- A second applicant must not see the first applicant's record.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
do $$
begin
  if (select count(*) from public.kp_creator_applications) <> 0 then
    raise exception 'Cross-applicant read isolation failed';
  end if;
end $$;

-- Applicant cannot choose an approval status; status is not an insertable column.
do $$
begin
  begin
    insert into public.kp_creator_applications
      (applicant_user_id,display_name,category,bio,status)
    values
      ('10000000-0000-4000-8000-000000000002','Applicant Two','Art & crafts',
       'Another creator profile with enough description.','approved');
    raise exception 'Applicant unexpectedly set an approved status';
  exception
    when insufficient_privilege then null;
  end;
end $$;

-- Marketplace admin can read applications, but private notes remain isolated.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
do $$
begin
  if (select count(*) from public.kp_creator_applications) <> 1 then
    raise exception 'Marketplace admin must read submitted applications';
  end if;
  if has_table_privilege('authenticated','private.kp_creator_application_notes','SELECT') then
    raise exception 'Private reviewer notes must not be exposed to authenticated clients';
  end if;
end $$;

rollback;
