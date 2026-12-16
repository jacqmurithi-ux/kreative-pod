# Production constraint definitions — batch 03

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: ordered constraints on `kp_*` and `shop_*` relations, LIMIT 30 OFFSET 60.
- All returned constraints validated; relation owner postgres.

| Schema | Relation | Constraint | Type | Validated | Definition |
|---|---|---|---|---|---|
| public | kp_variant_inventory | kp_variant_inventory_check | c | yes | CHECK (quantity_reserved >= 0 AND quantity_reserved <= quantity_on_hand) |
| public | kp_variant_inventory | kp_variant_inventory_pkey | p | yes | PRIMARY KEY (variant_id) |
| public | kp_variant_inventory | kp_variant_inventory_quantity_on_hand_check | c | yes | CHECK (quantity_on_hand >= 0) |
| public | kp_variant_inventory | kp_variant_inventory_variant_id_fkey | f | yes | FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT |
| public | shop_fulfillment_events | shop_fulfillment_events_actor_id_fkey | f | yes | FOREIGN KEY (actor_id) REFERENCES auth.users(id) |
| public | shop_fulfillment_events | shop_fulfillment_events_new_status_check | c | yes | CHECK (new_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| public | shop_fulfillment_events | shop_fulfillment_events_note_check | c | yes | CHECK (length(note) <= 500) |
| public | shop_fulfillment_events | shop_fulfillment_events_order_id_fkey | f | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE RESTRICT |
| public | shop_fulfillment_events | shop_fulfillment_events_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_fulfillment_events | shop_fulfillment_events_previous_status_check | c | yes | CHECK (previous_status = ANY (ARRAY['awaiting_processing'::text, 'processing'::text, 'ready_for_pickup'::text, 'dispatched'::text, 'completed'::text])) |
| public | shop_hero_collages | shop_hero_collages_button_label_check | c | yes | CHECK (char_length(button_label) >= 1 AND char_length(button_label) <= 60) |
| public | shop_hero_collages | shop_hero_collages_created_by_fkey | f | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| public | shop_hero_collages | shop_hero_collages_description_check | c | yes | CHECK (char_length(description) <= 500) |
| public | shop_hero_collages | shop_hero_collages_eyebrow_check | c | yes | CHECK (char_length(eyebrow) >= 1 AND char_length(eyebrow) <= 120) |
| public | shop_hero_collages | shop_hero_collages_headline_check | c | yes | CHECK (char_length(headline) >= 1 AND char_length(headline) <= 180) |
| public | shop_hero_collages | shop_hero_collages_images_check | c | yes | CHECK (jsonb_typeof(images) = 'array'::text AND jsonb_array_length(images) >= 1 AND jsonb_array_length(images) <= 6) |
| public | shop_hero_collages | shop_hero_collages_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_hero_collages | shop_hero_collages_title_check | c | yes | CHECK (char_length(title) >= 1 AND char_length(title) <= 120) |
| public | shop_hero_collages | shop_hero_collages_updated_by_fkey | f | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| public | shop_kenya_public_holidays | shop_kenya_public_holidays_pkey | p | yes | PRIMARY KEY (holiday_date) |
| public | shop_order_items | shop_order_items_customization_check | c | yes | CHECK (customization_fee_kes >= 0::numeric AND (custom_name IS NULL OR length(custom_name) >= 1 AND length(custom_name) <= 10) AND (custom_number IS NULL OR custom_number ~ '^[0-9]{1,2}$'::text)) |
| public | shop_order_items | shop_order_items_line_total_kes_check | c | yes | CHECK (line_total_kes > 0::numeric) |
| public | shop_order_items | shop_order_items_order_id_fkey | f | yes | FOREIGN KEY (order_id) REFERENCES shop_orders(id) ON DELETE CASCADE |
| public | shop_order_items | shop_order_items_pkey | p | yes | PRIMARY KEY (id) |
| public | shop_order_items | shop_order_items_product_id_fkey | f | yes | FOREIGN KEY (product_id) REFERENCES shop_products(id) |
| public | shop_order_items | shop_order_items_quantity_check | c | yes | CHECK (quantity >= 1 AND quantity <= 50) |
| public | shop_order_items | shop_order_items_unit_price_kes_check | c | yes | CHECK (unit_price_kes > 0::numeric) |
| public | shop_orders | shop_orders_amount_kes_check | c | yes | CHECK (amount_kes > 0::numeric) |
| public | shop_orders | shop_orders_currency_check | c | yes | CHECK (currency = 'KES'::text) |
| public | shop_orders | shop_orders_customer_email_check | c | yes | CHECK (length(btrim(customer_email)) >= 5 AND length(btrim(customer_email)) <= 254)

Type codes: f=foreign key, c=check, p=primary key, u=unique. Reconcile with protected pg_dump. No production DDL/DML executed.
