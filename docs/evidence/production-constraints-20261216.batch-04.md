# Production constraint definitions — batch 04

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: ordered constraints on `kp_*` and `shop_*` relations, LIMIT 30 OFFSET 90.
- All returned constraints validated; relation owner postgres.

| Schema | Relation | Constraint | Type | Validated | Definition |
|---|---|---|---|---|---|
| public | shop_orders | shop_orders_customer_id_fkey | f | yes | FOREIGN KEY (customer_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| public | shop_orders | shop_orders_customer_name_check | c | yes | CHECK (length(btrim(customer_name)) >= 2 AND length(btrim(customer_name)) <= 160) |
| public | shop_orders | shop_orders_customer_phone_check | c | yes | CHECK (length(btrim(customer_phone)) >= 7 AND length(btrim(customer_phone)) <= 32) |
| public | shop_orders | shop_orders_delivery_details_check | c | yes | CHECK (length(delivery_details) <= 1000) |
| public | shop_orders | shop_orders_fulfillment_check | c | yes | CHECK (fulfillment = ANY (ARRAY['pickup'::text, 'delivery'::text])) |
| public | shop_orders | shop_orders_fulfillment_status_check | c | yes | CHECK (fulfillment_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| public | shop_orders | shop_orders_order_number_key | u | yes | UNIQUE (order_number) |
| public | shop_orders | shop_orders_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_orders | shop_orders_status_check | c | yes | CHECK (status = ANY (ARRAY['pending_payment'::text, 'paid'::text, 'payment_review'::text, 'payment_failed'::text, 'expired'::text, 'cancelled'::text, 'fulfilled'::text])) |
| public | shop_payments | shop_payments_amount_kes_check | c | yes | CHECK (amount_kes > 0::numeric) |
| public | shop_payments | shop_payments_order_id_fkey | f | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE CASCADE |
| public | shop_payments | shop_payments_order_id_key | u | yes | UNIQUE (order_id) |
| public | shop_payments | shop_payments_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_payments | shop_payments_provider_check | c | yes | CHECK (provider = 'paystack'::text) |
| public | shop_payments | shop_payments_reference_key | u | yes | UNIQUE (reference) |
| public | shop_payments | shop_payments_status_check | c | yes | CHECK (status = ANY (ARRAY['initialized'::text, 'success'::text, 'failed'::text])) |
| public | shop_products | shop_products_category_check | c | yes | CHECK (length(btrim(category)) >= 1 AND length(btrim(category)) <= 80) |
| public | shop_products | shop_products_color_options_check | c | yes | CHECK (cardinality(color_options) <= 20 AND array_position(color_options, ''::text) IS NULL) |
| public | shop_products | shop_products_created_by_fkey | f | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| public | shop_products | shop_products_customization_fee_check | c | yes | CHECK ((customization_fee_kes IS NULL OR customization_fee_kes >= 0::numeric) AND (customization_enabled = false OR customization_fee_kes IS NOT NULL)) |
| public | shop_products | shop_products_description_check | c | yes | CHECK (length(description) <= 3000) |
| public | shop_products | shop_products_name_check | c | yes | CHECK (length(btrim(name)) >= 2 AND length(btrim(name)) <= 160) |
| public | shop_products | shop_products_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_products | shop_products_price_kes_check | c | yes | CHECK (price_kes > 0::numeric) |
| public | shop_products | shop_products_size_options_check | c | yes | CHECK (cardinality(size_options) <= 10 AND size_options <@ ARRAY['Small'::text, 'Medium'::text, 'Large'::text, '2XL'::text, '3XL'::text]) |
| public | shop_products | shop_products_stock_quantity_check | c | yes | CHECK (stock_quantity >= 0) |
| public | shop_products | shop_products_updated_by_fkey | f | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| public | shop_stock_movements | shop_stock_movements_actor_id_fkey | f | yes | FOREIGN KEY (actor_id) REFERENCES auth.users(id) |
| public | shop_stock_movements | shop_stock_movements_movement_type_check | c | yes | CHECK (movement_type = ANY (ARRAY['opening_stock'::text, 'adjustment'::text, 'sale'::text])) |
| public | shop_stock_movements | shop_stock_movements_order_id_fkey | f | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE RESTRICT

Type codes: f=foreign key, c=check, p=primary key, u=unique. Reconcile with protected pg_dump. No production DDL/DML executed.
