#!/usr/bin/env bash
set -euo pipefail
psql -v ON_ERROR_STOP=1 <<'SQL'
insert into public.kp_product_variants(id,product_id,creator_id,sku,size_label,color_label,attributes)
values ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','TEST-LAST-UNIT','L','Blue','{}');
insert into public.kp_variant_inventory(variant_id,quantity_on_hand,quantity_reserved)
values ('30000000-0000-4000-8000-000000000002',1,0);
SQL
set +e
psql -Atq -c "select public.kp_create_checkout('[{\"variant_id\":\"30000000-0000-4000-8000-000000000002\",\"quantity\":1}]'::jsonb,'a@example.invalid',null,0);" >/tmp/kp-concurrent-a.out 2>&1 &
a=$!
psql -Atq -c "select public.kp_create_checkout('[{\"variant_id\":\"30000000-0000-4000-8000-000000000002\",\"quantity\":1}]'::jsonb,'b@example.invalid',null,0);" >/tmp/kp-concurrent-b.out 2>&1 &
b=$!
wait "$a"; ra=$?
wait "$b"; rb=$?
set -e
success=0
[[ $ra -eq 0 ]] && success=$((success+1))
[[ $rb -eq 0 ]] && success=$((success+1))
if [[ $success -ne 1 ]]; then
  cat /tmp/kp-concurrent-a.out /tmp/kp-concurrent-b.out
  echo "Expected exactly one successful last-unit reservation; got $success"
  exit 1
fi
psql -v ON_ERROR_STOP=1 -c "DO \$\$ BEGIN IF (SELECT quantity_reserved FROM public.kp_variant_inventory WHERE variant_id='30000000-0000-4000-8000-000000000002') <> 1 THEN RAISE EXCEPTION 'last-unit reservation invariant failed'; END IF; END \$\$;"
echo "Concurrent last-unit reservation passed: exactly one checkout succeeded."
