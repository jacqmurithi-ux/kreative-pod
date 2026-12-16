# Production trigger-to-routine dependency edges — batch 001

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: non-internal triggers on kp_*/shop_* relations, LIMIT 10 OFFSET 0.
- Catalogs: pg_trigger, pg_class, pg_namespace, pg_proc, pg_depend.
- Returned rows: 7 (all rows in this bounded result). Trigger enabled code O means enabled in origin mode; dependency type n is normal.

| Relation | Trigger | Trigger function | Enabled | deptype |
|---|---|---|---|---|
| public.kp_product_variants | kp_variant_inventory_initialize | private.kp_initialize_variant_inventory() | O | n |
| public.shop_fulfillment_events | shop_fulfillment_events_no_change | private.shop_fulfillment_events_immutable() | O | n |
| public.shop_orders | shop_orders_estimated_fulfillment_dates | private.shop_set_estimated_fulfillment_dates() | O | n |
| public.shop_products | shop_products_audit_fields | private.shop_set_product_audit_fields() | O | n |
| public.shop_products | shop_products_reserved_stock_guard | private.shop_guard_reserved_stock() | O | n |
| public.shop_products | shop_products_stock_movement_log | private.shop_log_stock_movement() | O | n |
| public.shop_stock_movements | shop_stock_movements_no_update | private.shop_stock_movements_immutable() | O | n |

## Query

```sql
select ns.nspname as relation_schema,c.relname as relation_name,
 t.tgname as trigger_name,pn.nspname as function_schema,p.proname as function_name,
 pg_get_function_identity_arguments(p.oid) as function_arguments,
 t.tgenabled as trigger_enabled,d.deptype as dependency_type
from pg_trigger t
join pg_class c on c.oid=t.tgrelid
join pg_namespace ns on ns.oid=c.relnamespace
join pg_proc p on p.oid=t.tgfoid
join pg_namespace pn on pn.oid=p.pronamespace
left join pg_depend d on d.classid='pg_trigger'::regclass
 and d.objid=t.oid and d.refclassid='pg_proc'::regclass and d.refobjid=p.oid
where not t.tgisinternal
 and (left(c.relname,3)='kp_' or left(c.relname,5)='shop_')
order by ns.nspname,c.relname,t.tgname
limit 10 offset 0;
```

## Reconciliation notes

- This records trigger-to-function edges only. It does not contain trigger WHEN clauses, timing, events, row/statement scope, transition tables, or complete pg_get_triggerdef output. Those must be captured separately.
- Trigger enabled code O means enabled for origin/local sessions; retain raw code in the evidence.
- No production writes, grants, revokes or candidate migrations were executed.
