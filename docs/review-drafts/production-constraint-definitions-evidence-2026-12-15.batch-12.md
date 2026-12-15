# Exact production constraint definitions — batch 12 (2026-12-15)

Read-only capture from pg_constraint / pg_get_constraintdef. Project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.0.003. Scope: all 11 marketplace relations in public/private. All returned constraints are validated.

## public.kp_categories
- kp_categories_name_check [CHECK]: `CHECK (char_length(btrim(name)) >= 2 AND char_length(btrim(name)) <= 80)`
- kp_categories_parent_id_fkey [FOREIGN KEY]: `FOREIGN KEY (parent_id) REFERENCES kp_categories(id) ON DELETE RESTRICT`
- kp_categories_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_categories_slug_check [CHECK]: `CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)`
- kp_categories_slug_key [UNIQUE]: `UNIQUE (slug)`

## public.kp_creator_applications
- kp_creator_applications_applicant_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (applicant_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`
- kp_creator_applications_applicant_user_id_key [UNIQUE]: `UNIQUE (applicant_user_id)`
- kp_creator_applications_bio_check [CHECK]: `CHECK (char_length(btrim(bio)) >= 20 AND char_length(btrim(bio)) <= 1200)`
- kp_creator_applications_business_name_check [CHECK]: `CHECK (business_name IS NULL OR char_length(btrim(business_name)) <= 120)`
- kp_creator_applications_category_check [CHECK]: `CHECK (char_length(btrim(category)) >= 2 AND char_length(btrim(category)) <= 80)`
- kp_creator_applications_check [CHECK]: `CHECK (status = 'submitted'::text AND reviewer_user_id IS NULL AND reviewed_at IS NULL OR (status = ANY (ARRAY['under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) AND reviewer_user_id IS NOT NULL AND reviewed_at IS NOT NULL)`
- kp_creator_applications_display_name_check [CHECK]: `CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 100)`
- kp_creator_applications_location_label_check [CHECK]: `CHECK (location_label IS NULL OR char_length(btrim(location_label)) <= 120)`
- kp_creator_applications_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_creator_applications_public_link_check [CHECK]: `CHECK (public_link IS NULL OR char_length(public_link) <= 500)`
- kp_creator_applications_reviewer_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`
- kp_creator_applications_status_check [CHECK]: `CHECK (status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text]))`

## public.kp_creator_members
- kp_creator_members_creator_id_fkey [FOREIGN KEY]: `FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT`
- kp_creator_members_membership_role_check [CHECK]: `CHECK (membership_role = ANY (ARRAY['owner'::text, 'manager'::text, 'fulfilment'::text]))`
- kp_creator_members_pkey [PRIMARY KEY]: `PRIMARY KEY (creator_id, user_id)`
- kp_creator_members_status_check [CHECK]: `CHECK (status = ANY (ARRAY['invited'::text, 'active'::text, 'suspended'::text]))`
- kp_creator_members_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`

## public.kp_creators
- kp_creators_display_name_check [CHECK]: `CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 120)`
- kp_creators_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_creators_slug_check [CHECK]: `CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)`
- kp_creators_slug_key [UNIQUE]: `UNIQUE (slug)`
- kp_creators_status_check [CHECK]: `CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'closed'::text]))`

## public.kp_product_variants
- kp_product_variants_attributes_check [CHECK]: `CHECK (jsonb_typeof(attributes) = 'object'::text)`
- kp_product_variants_id_product_id_creator_id_key [UNIQUE]: `UNIQUE (id, product_id, creator_id)`
- kp_product_variants_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_product_variants_price_override_kes_check [CHECK]: `CHECK (price_override_kes IS NULL OR price_override_kes >= 0)`
- kp_product_variants_product_id_creator_id_fkey [FOREIGN KEY]: `FOREIGN KEY (product_id, creator_id) REFERENCES kp_products(id, creator_id) ON DELETE RESTRICT`

## public.kp_products
- kp_products_category_id_fkey [FOREIGN KEY]: `FOREIGN KEY (category_id) REFERENCES kp_categories(id) ON DELETE SET NULL`
- kp_products_condition_check [CHECK]: `CHECK (condition = ANY (ARRAY['new'::text, 'used'::text, 'made_to_order'::text]))`
- kp_products_creator_id_fkey [FOREIGN KEY]: `FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT`
- kp_products_creator_id_slug_key [UNIQUE]: `UNIQUE (creator_id, slug)`
- kp_products_description_check [CHECK]: `CHECK (char_length(description) <= 5000)`
- kp_products_id_creator_id_key [UNIQUE]: `UNIQUE (id, creator_id)`
- kp_products_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_products_price_kes_check [CHECK]: `CHECK (price_kes >= 0)`
- kp_products_slug_check [CHECK]: `CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)`
- kp_products_status_check [CHECK]: `CHECK (status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'published'::text, 'rejected'::text, 'archived'::text]))`
- kp_products_title_check [CHECK]: `CHECK (char_length(btrim(title)) >= 2 AND char_length(btrim(title)) <= 160)`

## public.kp_variant_inventory
- kp_variant_inventory_check [CHECK]: `CHECK (quantity_reserved >= 0 AND quantity_reserved <= quantity_on_hand)`
- kp_variant_inventory_pkey [PRIMARY KEY]: `PRIMARY KEY (variant_id)`
- kp_variant_inventory_quantity_on_hand_check [CHECK]: `CHECK (quantity_on_hand >= 0)`
- kp_variant_inventory_variant_id_fkey [FOREIGN KEY]: `FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT`

## private.kp_creator_application_notes
- kp_creator_application_notes_application_id_fkey [FOREIGN KEY]: `FOREIGN KEY (application_id) REFERENCES kp_creator_applications(id) ON DELETE RESTRICT`
- kp_creator_application_notes_note_check [CHECK]: `CHECK (char_length(btrim(note)) >= 1 AND char_length(btrim(note)) <= 2000)`
- kp_creator_application_notes_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_creator_application_notes_reviewer_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`

## private.kp_inventory_events
- kp_inventory_events_actor_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`
- kp_inventory_events_event_type_check [CHECK]: `CHECK (event_type = ANY (ARRAY['opening'::text, 'restock'::text, 'reserve'::text, 'release'::text, 'sale'::text, 'adjustment'::text, 'return'::text]))`
- kp_inventory_events_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`
- kp_inventory_events_variant_id_fkey [FOREIGN KEY]: `FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT`

## private.kp_marketplace_admins
- kp_marketplace_admins_created_by_fkey [FOREIGN KEY]: `FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE RESTRICT`
- kp_marketplace_admins_pkey [PRIMARY KEY]: `PRIMARY KEY (user_id)`
- kp_marketplace_admins_role_check [CHECK]: `CHECK (role = ANY (ARRAY['operations'::text, 'finance'::text, 'moderator'::text, 'superadmin'::text]))`
- kp_marketplace_admins_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`

## private.kp_marketplace_audit
- kp_marketplace_audit_actor_user_id_fkey [FOREIGN KEY]: `FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT`
- kp_marketplace_audit_pkey [PRIMARY KEY]: `PRIMARY KEY (id)`

## Validation
The two bounded production queries returned 54 constraint rows across the 11 scoped relations; all had `convalidated=true`. Definitions above reproduce each returned definition. This file does not include the raw query JSON envelope, but preserves all definition strings and validation flags. No data rows were queried.

No production writes or candidate SQL changes were made.
