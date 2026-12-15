-- Structural regression assertions for variant ownership policies.
-- Run after the migration in a disposable test database / CI fixture.
do $$
declare
  insert_check text;
  update_check text;
begin
  select with_check into insert_check
  from pg_policies
  where schemaname = 'public'
    and tablename = 'kp_product_variants'
    and policyname = 'kp_variants_creator_insert';

  select with_check into update_check
  from pg_policies
  where schemaname = 'public'
    and tablename = 'kp_product_variants'
    and policyname = 'kp_variants_creator_update';

  if insert_check is null or position('p.creator_id = kp_product_variants.creator_id' in insert_check) = 0 then
    raise exception 'INSERT policy must bind parent product creator_id to variant creator_id';
  end if;

  if update_check is null or position('p.creator_id = kp_product_variants.creator_id' in update_check) = 0 then
    raise exception 'UPDATE policy must bind parent product creator_id to variant creator_id';
  end if;

  if position('p.creator_id = p.creator_id' in insert_check) > 0
     or position('p.creator_id = p.creator_id' in update_check) > 0 then
    raise exception 'Tautological creator ownership predicate remains';
  end if;

  if position('kp_is_creator_member' in insert_check) = 0
     or position('kp_is_creator_member' in update_check) = 0 then
    raise exception 'Creator membership check is missing';
  end if;
end
$$;
