# Production dependency evidence — bounded summary, 2026-12-16

- Project: owvvimydkjsjlrmnzvdi
- Read-only catalog evidence only.
- Status: PARTIAL. This is a bounded summary of previously captured catalogue batches, not a complete dependency closure. Do not use it as a standalone baseline or migration specification.

## Captured dependency classes

| Dependency class | Captured result | Completeness |
|---|---:|---|
| Marketplace foreign keys on kp_* relations | 16 | Bounded query returned 16; reconcile against dump |
| Legacy shop foreign keys on shop_* relations | 13 | Bounded query returned 13; reconcile against dump |
| Non-internal triggers on kp_*/shop_* relations | 7 | Trigger inventory saved separately |
| Identity sequence dependencies in inspected scope | 9 | Does not establish absence of all other sequence dependencies |
| User-defined domains/enums/ranges in public/private | 0 | Only those type classes and schemas were checked |
| Composite relation row types | 55 | Automatically associated relation row types; not independent user-defined type definitions |
| Installed extensions | 7 | Direct extension members captured separately |

## Known cross-object edges

- private.kp_creator_application_notes.application_id references public.kp_creator_applications(id).
- private.kp_inventory_events.variant_id references public.kp_product_variants(id).
- Marketplace and shop relations contain multiple foreign keys to auth.users(id).
- private.kp_inventory_events is an inventory event/audit relation; the stock authority is public.kp_variant_inventory.
- private.kp_marketplace_admins is the live marketplace admin relation.
- Trigger kp_variant_inventory_initialize calls private.kp_initialize_variant_inventory(), which inserts into public.kp_variant_inventory.
- Trigger shop_orders_estimated_fulfillment_dates calls private.shop_set_estimated_fulfillment_dates(), which calls public.shop_add_business_days(date,integer) and reads public.shop_order_items and public.shop_products.
- Trigger shop_products_stock_movement_log calls private.shop_log_stock_movement(), which writes public.shop_stock_movements.
- Trigger shop_products_reserved_stock_guard calls private.shop_guard_reserved_stock(), which reads public.shop_order_items and public.shop_orders.

## Explicit limitations

1. The earlier broad cross-catalog dependency query was truncated. It is discarded as incomplete.
2. PostgreSQL catalog dependencies do not reliably enumerate all relation references embedded in PL/pgSQL source bodies. Source review and protected schema export reconciliation are required.
3. The 16 and 13 FK counts are scope-filtered counts, not a full-database FK inventory.
4. The nine identity sequence dependencies were only for the inspected scope; they do not prove there are no other sequences or sequence defaults.
5. Extension membership and extension transitive/runtime dependencies must remain separate.
6. No complete dependency graph, ownership graph, ACL graph, or baseline has been reconstructed.

## Required next capture

- Re-run dependency queries by object class and bounded result pages, recording catalog IDs, dependency type, referenced object identity, owning object identity and deparsed definitions where available.
- Capture rewrite/view dependencies, indexes and constraints separately.
- Extract all function definitions and inspect SQL/PLpgSQL body references.
- Reconcile all results with the protected PostgreSQL 17.11 schema-only export.
- No production DDL/DML, grants, revokes or candidate migrations were executed.
