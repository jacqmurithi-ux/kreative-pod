# Production constraint definitions — batch 05 final page

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: ordered constraints on `kp_*` and `shop_*` relations, LIMIT 30 OFFSET 120.
- Returned rows: 6; all validated; relation owner postgres.

| Schema | Relation | Constraint | Type | Validated | Definition |
|---|---|---|---|---|---|
| public | shop_stock_movements | shop_stock_movements_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_stock_movements | shop_stock_movements_product_id_fkey | f | yes | FOREIGN KEY (product_id) REFERENCES shop_products(id) ON DELETE RESTRICT |
| public | shop_stock_movements | shop_stock_movements_quantity_after_check | c | yes | CHECK (quantity_after >= 0) |
| public | shop_stock_movements | shop_stock_movements_quantity_before_check | c | yes | CHECK (quantity_before >= 0) |
| public | shop_stock_movements | shop_stock_movements_quantity_change_check | c | yes | CHECK (quantity_change <> 0) |
| public | shop_stock_movements | shop_stock_movements_reason_check | c | yes | CHECK (length(btrim(reason)) >= 2 AND length(btrim(reason)) <= 500)

The count query returned 126 total constraints. Pages at offsets 0, 30, 60, 90 and 120 account for 126 rows. This is catalog evidence; reconcile with protected pg_dump before reconstruction. No production DDL/DML executed.
