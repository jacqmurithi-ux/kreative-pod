#!/usr/bin/env bash
set -euo pipefail
export PGPASSWORD=postgres
PSQL=(psql -h 127.0.0.1 -p 55432 -U postgres -d postgres -v ON_ERROR_STOP=1 -X -qAt)
"${PSQL[@]}" <<'SQL'
insert into public.kp_product_variants(id,product_id,title)
values ('30000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','Last unit')
on conflict (id) do nothing;
insert into public.kp_variant_inventory(variant_id,on_hand,reserved)
values ('30000000-0000-4000-8000-000000000003',1,0)
on conflict (variant_id) do update set on_hand=1,reserved=0;
SQL
checkout_sql="select public.kp_create_checkout('[{\\"variant_id\\":\\"30000000-0000-4000-8000-000000000003\\",\\"quantity\\":1}]'::jsonb,'race@example.com',null,0);"
set +e
"${PSQL[@]}" -c "$checkout_sql" >/tmp/kp-race-a.out 2>&1 & a=$!
"${PSQL[@]}" -c "$checkout_sql" >/tmp/kp-race-b.out 2>&1 & b=$!
wait "$a"; sa=$?
wait "$b"; sb=$?
set -e
if [[ $sa -eq 0 && $sb -eq 0 ]]; then
  echo "Both competing checkouts succeeded; oversell detected"; exit 1
fi
if [[ $sa -ne 0 && $sb -ne 0 ]]; then
  echo "Both competing checkouts failed unexpectedly"; cat /tmp/kp-race-a.out /tmp/kp-race-b.out; exit 1
fi
count=$("${PSQL[@]}" -c "select count(*) from public.kp_payment_attempts pa join public.kp_order_items oi on true join public.kp_creator_orders co on co.id=oi.creator_order_id and co.order_id=pa.order_id where oi.variant_id='30000000-0000-4000-8000-000000000003';")
reserved=$("${PSQL[@]}" -c "select reserved from public.kp_variant_inventory where variant_id='30000000-0000-4000-8000-000000000003';")
if [[ "$count" != "1" || "$reserved" != "1" ]]; then
  echo "Concurrent checkout reconciliation failed: orders=$count reserved=$reserved"; exit 1
fi
echo "PASS: exactly one of two concurrent last-unit checkouts succeeded."
