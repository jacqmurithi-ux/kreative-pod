-- Behavioral RLS tests for creator variant ownership.
-- Run after the marketplace foundation, fixture, and ownership migration.
begin;
insert into auth.users(id,email) values
 ('20000000-0000-4000-8000-000000000001','variant-a@example.test'),
 ('20000000-0000-4000-8000-000000000002','variant-b@example.test'),
 ('20000000-0000-4000-8000-000000000003','variant-admin@example.test')
on conflict (id) do nothing;
insert into public.kp_creators(id,slug,display_name,status) values
 ('30000000-0000-4000-8000-000000000001','variant-owner-a','Variant Owner A','active'),
 ('30000000-0000-4000-8000-000000000002','variant-owner-b','Variant Owner B','active')
on conflict (id) do nothing;
insert into public.kp_creator_members(creator_id,user_id,membership_role,status) values
 ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','owner','active'),
 ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','owner','active')
on conflict (creator_id,user_id) do nothing;
insert into public.kp_marketplace_admins(user_id,role,active)
values ('20000000-0000-4000-8000-000000000003','superadmin',true)
on conflict (user_id) do update set active=true;
insert into public.kp_products(id,creator_id,title,slug,price_kes,currency,status) values
 ('40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','Product A','variant-product-a',1000,'KES','draft'),
 ('40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000002','Product B','variant-product-b',1200,'KES','draft')
on conflict (id) do nothing;
insert into public.kp_product_variants(id,product_id,creator_id,title,sku) values
 ('50000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000002','B variant','B-001')
on conflict (id) do nothing;

set local role authenticated;
select set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);

-- A creator can create a variant for their own draft product.
insert into public.kp_product_variants(id,product_id,creator_id,title,sku) values
 ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','A variant','A-001');

do $$
declare n integer;
begin
  select count(*) into n from public.kp_product_variants where id='50000000-0000-4000-8000-000000000002';
  if n <> 0 then raise exception 'Creator A can read Creator B variant'; end if;
  begin
    insert into public.kp_product_variants(product_id,creator_id,title,sku)
    values ('40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000001','Wrong parent','A-BAD');
    raise exception 'Creator A inserted a variant against Creator B product';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.kp_product_variants(product_id,creator_id,title,sku)
    values ('40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000002','Impersonated owner','A-BAD2');
    raise exception 'Creator A inserted a variant as Creator B';
  exception when insufficient_privilege then null;
  end;
  update public.kp_product_variants set title='A updated own variant'
  where id='50000000-0000-4000-8000-000000000001';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'Creator A could not update own variant'; end if;
  begin
    update public.kp_product_variants set product_id='40000000-0000-4000-8000-000000000002'
    where id='50000000-0000-4000-8000-000000000001';
    raise exception 'Creator A reassigned own variant to Creator B product';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.kp_product_variants set creator_id='30000000-0000-4000-8000-000000000002',
      product_id='40000000-0000-4000-8000-000000000002'
    where id='50000000-0000-4000-8000-000000000001';
    raise exception 'Creator A transferred variant ownership to Creator B';
  exception when insufficient_privilege then null;
  end;
  update public.kp_product_variants set title='should not change'
  where id='50000000-0000-4000-8000-000000000002';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Creator A updated Creator B row'; end if;
end $$;

-- Marketplace administrator can manage a matching parent/variant pair.
select set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
update public.kp_product_variants set title='Admin verified update'
where id='50000000-0000-4000-8000-000000000002';
do $$ begin
  if not exists(select 1 from public.kp_product_variants where id='50000000-0000-4000-8000-000000000002' and title='Admin verified update') then
    raise exception 'Marketplace admin could not update a valid variant';
  end if;
end $$;
reset role;
rollback;
