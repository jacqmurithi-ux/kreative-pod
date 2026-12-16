# Production catalog evidence — relation inventory batch 01

- Captured: 2026-12-16
- Target: Supabase project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11 (version is based on previously captured production evidence; this query does not independently report server_version).
- Method: read-only catalog query through Supabase SQL connector.
- Scope: relations in `public` and `private` whose names begin `kp_` or `shop_`; relation kinds table/partitioned table/view/materialized view/foreign table.
- Purpose: inventory ownership, RLS flags, columns, constraints, indexes and non-internal triggers.
- Limitation: this is a bounded relation inventory, not a complete schema dump, dependency closure, grants/ACL export, or reconstruction of all definitions.

## Query

```sql
select
  n.nspname as schema_name,
  c.relname as relation_name,
  c.relkind,
  c.relpersistence,
  pg_get_userbyid(c.relowner) as owner,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as force_rls,
  count(distinct a.attnum) filter (where a.attnum > 0 and not a.attisdropped) as live_column_count,
  count(distinct con.oid) as constraint_count,
  count(distinct i.indexrelid) as index_count,
  count(distinct t.oid) filter (where t.oid is not null and not t.tgisinternal) as non_internal_trigger_count
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
left join pg_attribute a on a.attrelid=c.oid
left join pg_constraint con on con.conrelid=c.oid
left join pg_index i on i.indrelid=c.oid
left join pg_trigger t on t.tgrelid=c.oid
where n.nspname in ('public','private')
  and (c.relname like 'kp\_%' escape '\\' or c.relname like 'shop\_%' escape '\\')
  and c.relkind in ('r','p','v','m','f')
group by n.nspname,c.relname,c.relkind,c.relpersistence,c.relowner,c.relrowsecurity,c.relforcerowsecurity
order by n.nspname,c.relname;
```

## Returned rows

| Schema | Relation | Kind | Owner | RLS | FORCE RLS | Columns | Constraints | Indexes | Non-internal triggers |
|---|---|---:|---|---:|---:|---:|---:|---:|---:|
| private | kp_creator_application_notes | r | postgres | yes | no | 5 | 4 | 1 | 0 |
| private | kp_inventory_events | r | postgres | yes | no | 9 | 4 | 2 | 0 |
| private | kp_marketplace_admins | r | postgres | yes | no | 5 | 4 | 1 | 0 |
| private | kp_marketplace_audit | r | postgres | yes | no | 7 | 2 | 2 | 0 |
| private | shop_checkout_rate_limits | r | postgres | no | no | 3 | 3 | 2 | 0 |
| public | kp_categories | r | postgres | yes | no | 6 | 5 | 2 | 0 |
| public | kp_creator_applications | r | postgres | yes | no | 13 | 12 | 3 | 0 |
| public | kp_creator_members | r | postgres | yes | no | 5 | 5 | 2 | 0 |
| public | kp_creators | r | postgres | yes | no | 7 | 5 | 2 | 0 |
| public | kp_product_variants | r | postgres | yes | no | 10 | 5 | 4 | 1 |
| public | kp_products | r | postgres | yes | no | 11 | 11 | 5 | 0 |
| public | kp_variant_inventory | r | postgres | yes | no | 4 | 4 | 1 | 0 |
| public | shop_fulfillment_events | r | postgres | yes | no | 7 | 6 | 2 | 1 |
| public | shop_hero_collages | r | postgres | yes | no | 12 | 9 | 2 | 0 |
| public | shop_kenya_public_holidays | r | postgres | yes | no | 4 | 1 | 1 | 0 |
| public | shop_order_items | r | postgres | yes | no | 12 | 7 | 3 | 0 |
| public | shop_orders | r | postgres | yes | no | 21 | 12 | 5 | 1 |
| public | shop_payments | r | postgres | yes | no | 9 | 7 | 3 | 0 |
| public | shop_products | r | postgres | yes | no | 17 | 11 | 4 | 3 |
| public | shop_stock_movements | r | postgres | yes | no | 10 | 9 | 4 | 1 |

## Immediate observations

1. The live marketplace administrator relation is `private.kp_marketplace_admins`, not `public.kp_marketplace_admins`.
2. The live inventory authority includes `public.kp_product_variants` and `public.kp_variant_inventory`; `private.kp_inventory_events` is a distinct event relation. No product-level `kp_inventory` relation appears in this bounded result.
3. `private.shop_checkout_rate_limits` has RLS disabled. This is recorded as a separate legacy-shop advisory only; this evidence task did not change it.
4. All returned relations are owned by `postgres`. All returned relations except `private.shop_checkout_rate_limits` report RLS enabled. None report FORCE RLS enabled.
5. The counts are inventory counts only. They do not capture exact column definitions, constraint/index/trigger definitions, policies, relation ACLs, role memberships or dependency closure.

## Evidence integrity

This file records the rows returned by the query in the tool session. It is not a raw pg_dump and does not replace the protected ownership/grant-preserving schema-only export. The GitHub commit and a subsequent fetch verification must be recorded separately. A Git blob SHA is not a SHA-256 checksum.
