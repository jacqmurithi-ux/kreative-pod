# Production constraint definitions — batch 02

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: ordered constraints on `kp_*` and `shop_*` relations, LIMIT 30 OFFSET 30.
- All returned constraints validated; relation owner postgres.

| Schema | Relation | Constraint | Type | Validated | Definition |
|---|---|---|---|---|---|
| public | kp_creator_applications | kp_creator_applications_pkey | p | yes | PRIMARY KEY (id) |
| public | kp_creator_applications | kp_creator_applications_public_link_check | c | yes | CHECK (public_link IS NULL OR char_length(public_link) <= 500) |
| public | kp_creator_applications | kp_creator_applications_reviewer_user_id_fkey | f | yes | FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| public | kp_creator_applications | kp_creator_applications_status_check | c | yes | CHECK (status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) |
| public | kp_creator_members | kp_creator_members_creator_id_fkey | f | yes | FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT |
| public | kp_creator_members | kp_creator_members_membership_role_check | c | yes | CHECK (membership_role = ANY (ARRAY['owner'::text, 'manager'::text, 'fulfilment'::text])) |
| public | kp_creator_members | kp_creator_members_pkey | p | yes | PRIMARY KEY (creator_id, user_id) |
| public | kp_creator_members | kp_creator_members_status_check | c | yes | CHECK (status = ANY (ARRAY['invited'::text, 'active'::text, 'suspended'::text])) |
| public | kp_creator_members | kp_creator_members_user_id_fkey | f | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| public | kp_creators | kp_creators_display_name_check | c | yes | CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 120) |
| public | kp_creators | kp_creators_pkey | p | yes | PRIMARY KEY (id) |
| public | kp_creators | kp_creators_slug_check | c | yes | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| public | kp_creators | kp_creators_slug_key | u | yes | UNIQUE (slug) |
| public | kp_creators | kp_creators_status_check | c | yes | CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'closed'::text])) |
| public | kp_product_variants | kp_product_variants_attributes_check | c | yes | CHECK (jsonb_typeof(attributes) = 'object'::text) |
| public | kp_product_variants | kp_product_variants_id_product_id_creator_id_key | u | yes | UNIQUE (id, product_id, creator_id) |
| public | kp_product_variants | kp_product_variants_pkey | p | yes | PRIMARY KEY (id) |
| public | kp_product_variants | kp_product_variants_price_override_kes_check | c | yes | CHECK (price_override_kes IS NULL OR price_override_kes >= 0) |
| public | kp_product_variants | kp_product_variants_product_id_creator_id_fkey | f | yes | FOREIGN KEY (product_id, creator_id) REFERENCES kp_products(id, creator_id) ON DELETE RESTRICT |
| public | kp_products | kp_products_category_id_fkey | f | yes | FOREIGN KEY (category_id) REFERENCES kp_categories(id) ON DELETE SET NULL |
| public | kp_products | kp_products_condition_check | c | yes | CHECK (condition = ANY (ARRAY['new'::text, 'used'::text, 'made_to_order'::text])) |
| public | kp_products | kp_products_creator_id_fkey | f | yes | FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT |
| public | kp_products | kp_products_creator_id_slug_key | u | yes | UNIQUE (creator_id, slug) |
| public | kp_products | kp_products_description_check | c | yes | CHECK (char_length(description) <= 5000) |
| public | kp_products | kp_products_id_creator_id_key | u | yes | UNIQUE (id, creator_id) |
| public | kp_products | kp_products_pkey | p | yes | PRIMARY KEY (id) |
| public | kp_products | kp_products_price_kes_check | c | yes | CHECK (price_kes >= 0) |
| public | kp_products | kp_products_slug_check | c | yes | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| public | kp_products | kp_products_status_check | c | yes | CHECK (status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'published'::text, 'rejected'::text, 'archived'::text])) |
| public | kp_products | kp_products_title_check | c | yes | CHECK (char_length(btrim(title)) >= 2 AND char_length(btrim(title)) <= 160)

Type codes: f=foreign key, c=check, p=primary key, u=unique. Reconcile with protected pg_dump. No production DDL/DML executed.
