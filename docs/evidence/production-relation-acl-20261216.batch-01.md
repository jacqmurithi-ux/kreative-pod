# Production relation ACL evidence — bounded marketplace/shop scope

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Method: read-only catalog query over `pg_class`/`pg_namespace`; effective checks via `has_table_privilege`.
- Scope: 20 relations in schemas public/private with `kp_` or `shop_` prefixes.
- This records raw relation ACLs and selected effective privilege checks. It does not complete schema ACL, routine ACL, default ACL, membership-path, sequence ACL, column ACL or creator-role/default-privilege reconciliation.

## Query

```sql
select n.nspname as schema_name,c.relname as relation_name,
       pg_get_userbyid(c.relowner) as owner,c.relacl::text as raw_acl,
       has_table_privilege('anon',c.oid,'SELECT') as anon_select,
       has_table_privilege('authenticated',c.oid,'SELECT') as authenticated_select,
       has_table_privilege('service_role',c.oid,'SELECT') as service_role_select,
       has_table_privilege('anon',c.oid,'INSERT') as anon_insert,
       has_table_privilege('authenticated',c.oid,'INSERT') as authenticated_insert,
       has_table_privilege('service_role',c.oid,'INSERT') as service_role_insert
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname in ('public','private')
  and (left(c.relname,3)='kp_' or left(c.relname,5)='shop_')
  and c.relkind in ('r','p','v','m','f')
order by n.nspname,c.relname;
```

## Raw ACL and effective SELECT/INSERT checks

| Relation | Owner | Raw ACL | anon S/I | authenticated S/I | service_role S/I |
|---|---|---|---|---|---|
| private.kp_creator_application_notes | postgres | {postgres=arwdDxtm/postgres} | no/no | no/no | no/no |
| private.kp_inventory_events | postgres | {postgres=arwdDxtm/postgres} | no/no | no/no | no/no |
| private.kp_marketplace_admins | postgres | {postgres=arwdDxtm/postgres} | no/no | no/no | no/no |
| private.kp_marketplace_audit | postgres | {postgres=arwdDxtm/postgres} | no/no | no/no | no/no |
| private.shop_checkout_rate_limits | postgres | {postgres=arwdDxtm/postgres} | no/no | no/no | no/no |
| public.kp_categories | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,anon=r/postgres,authenticated=r/postgres} | yes/no | yes/no | yes/yes |
| public.kp_creator_applications | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/yes |
| public.kp_creator_members | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/yes |
| public.kp_creators | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres} | yes/no | yes/no | yes/yes |
| public.kp_product_variants | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres} | yes/no | yes/no | yes/yes |
| public.kp_products | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres} | yes/no | yes/no | yes/yes |
| public.kp_variant_inventory | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres} | yes/no | yes/no | yes/yes |
| public.shop_fulfillment_events | postgres | {postgres=arwdDxtm/postgres,service_role=rxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/no |
| public.shop_hero_collages | postgres | {postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres} | yes/yes | yes/yes | yes/yes |
| public.shop_kenya_public_holidays | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres} | no/no | no/no | yes/yes |
| public.shop_order_items | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/yes |
| public.shop_orders | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/yes |
| public.shop_payments | postgres | {postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/yes |
| public.shop_products | postgres | {postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=ardDxtm/postgres,service_role=arwdDxtm/postgres} | yes/yes | yes/yes | yes/yes |
| public.shop_stock_movements | postgres | {postgres=arwdDxtm/postgres,service_role=rxtm/postgres,authenticated=r/postgres} | no/no | yes/no | yes/no |

S/I means SELECT/INSERT. These checks are effective table privileges for the named roles and do not include row-level policy outcomes. The `relacl` value is the raw ACL representation returned by PostgreSQL; `NULL` would require separate default-ACL interpretation, but none of these 20 relation rows returned NULL.

## Discrepancies and review flags

1. The private marketplace administration, inventory-event, audit and checkout-rate-limit relations expose no SELECT or INSERT to anon, authenticated or service_role through their direct table ACLs. Access paths must be reviewed through security-definer routines and policies; do not infer they are inaccessible in every execution context.
2. Public creator/product catalogue relations grant SELECT to anon and authenticated; creator application/member relations grant SELECT to authenticated but not anon.
3. `public.shop_hero_collages` and `public.shop_products` have broad direct ACLs, including INSERT for anon/authenticated. RLS policy review is essential; ACL alone does not determine row access.
4. `public.shop_fulfillment_events` and `public.shop_stock_movements` have authenticated SELECT and service_role SELECT, but no direct INSERT for those roles in the reported ACL checks.
5. This is not a security approval and not a proposal to change grants.

## Reconciliation boundary

Compare every raw ACL with protected pg_dump `GRANT` statements and catalog evidence. Separately reconcile RLS policies, schema USAGE, routine EXECUTE, column grants, default ACLs and inherited membership paths. No production writes, grants or revokes were executed.
