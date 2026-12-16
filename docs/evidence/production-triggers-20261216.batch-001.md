# Production trigger definitions — batch 001

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: non-internal triggers on kp_*/shop_* relations; LIMIT 10 OFFSET 0.
- Method: pg_get_triggerdef(oid,true); catalog metadata from pg_trigger/pg_class/pg_namespace/pg_proc.
- Returned rows: 7. All have enabled code O (origin/local enabled).

| Relation | Trigger | Definition | Enabled |
|---|---|---|---|
| public.kp_product_variants | kp_variant_inventory_initialize | CREATE TRIGGER kp_variant_inventory_initialize AFTER INSERT ON kp_product_variants FOR EACH ROW EXECUTE FUNCTION private.kp_initialize_variant_inventory() | O |
| public.shop_fulfillment_events | shop_fulfillment_events_no_change | CREATE TRIGGER shop_fulfillment_events_no_change BEFORE DELETE OR UPDATE ON shop_fulfillment_events FOR EACH ROW EXECUTE FUNCTION private.shop_fulfillment_events_immutable() | O |
| public.shop_orders | shop_orders_estimated_fulfillment_dates | CREATE TRIGGER shop_orders_estimated_fulfillment_dates BEFORE INSERT OR UPDATE OF status, paid_at ON shop_orders FOR EACH ROW EXECUTE FUNCTION private.shop_set_estimated_fulfillment_dates() | O |
| public.shop_products | shop_products_audit_fields | CREATE TRIGGER shop_products_audit_fields BEFORE INSERT OR UPDATE ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_set_product_audit_fields() | O |
| public.shop_products | shop_products_reserved_stock_guard | CREATE TRIGGER shop_products_reserved_stock_guard BEFORE UPDATE OF stock_quantity ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_guard_reserved_stock() | O |
| public.shop_products | shop_products_stock_movement_log | CREATE TRIGGER shop_products_stock_movement_log AFTER INSERT OR UPDATE OF stock_quantity ON shop_products FOR EACH ROW EXECUTE FUNCTION private.shop_log_stock_movement() | O |
| public.shop_stock_movements | shop_stock_movements_no_update | CREATE TRIGGER shop_stock_movements_no_update BEFORE DELETE OR UPDATE ON shop_stock_movements FOR EACH ROW EXECUTE FUNCTION private.shop_stock_movements_immutable() | O |

## Query

```sql
select ns.nspname as relation_schema,c.relname as relation_name,t.tgname as trigger_name,
 pn.nspname as function_schema,p.proname as function_name,
 pg_get_triggerdef(t.oid,true) as trigger_definition,t.tgenabled as enabled_code,
 t.tgisinternal as is_internal
from pg_trigger t join pg_class c on c.oid=t.tgrelid
join pg_namespace ns on ns.oid=c.relnamespace
join pg_proc p on p.oid=t.tgfoid join pg_namespace pn on pn.oid=p.pronamespace
where not t.tgisinternal and (left(c.relname,3)='kp_' or left(c.relname,5)='shop_')
order by ns.nspname,c.relname,t.tgname limit 10 offset 0;
```

## Interpretation

- Full timing/event/update-column/row-level execution definitions are retained from pg_get_triggerdef.
- No WHEN clauses were present in the returned definitions.
- This is a complete page for the current filtered result (7 rows); reconcile the inventory count against the protected export before treating the full trigger set as complete.
- No production writes, grants, revokes or candidate migrations were executed.
