# Production column catalogue — batch 11A (2026-12-15)

Read-only pg_attribute/pg_attrdef output persisted for eight marketplace relations. Null defaults and empty identity/generated markers are represented as NULL / empty.

## private.kp_creator_application_notes
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|application_id|uuid|yes|NULL|
|3|reviewer_user_id|uuid|yes|NULL|
|4|note|text|yes|NULL|
|5|created_at|timestamp with time zone|yes|now()|

## private.kp_inventory_events
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|variant_id|uuid|yes|NULL|
|3|event_type|text|yes|NULL|
|4|quantity_delta|integer|yes|NULL|
|5|reference_type|text|no|NULL|
|6|reference_id|uuid|no|NULL|
|7|actor_user_id|uuid|no|NULL|
|8|reason|text|no|NULL|
|9|created_at|timestamp with time zone|yes|now()|

## private.kp_marketplace_admins
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|user_id|uuid|yes|NULL|
|2|role|text|yes|NULL|
|3|active|boolean|yes|true|
|4|created_at|timestamp with time zone|yes|now()|
|5|created_by|uuid|no|NULL|

## private.kp_marketplace_audit
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|actor_user_id|uuid|no|NULL|
|3|action|text|yes|NULL|
|4|entity_type|text|yes|NULL|
|5|entity_id|uuid|no|NULL|
|6|details|jsonb|yes|'{}'::jsonb|
|7|created_at|timestamp with time zone|yes|now()|

## public.kp_categories
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|parent_id|uuid|no|NULL|
|3|name|text|yes|NULL|
|4|slug|text|yes|NULL|
|5|active|boolean|yes|true|
|6|sort_order|integer|yes|0|

## public.kp_creator_applications
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|applicant_user_id|uuid|yes|NULL|
|3|display_name|text|yes|NULL|
|4|business_name|text|no|NULL|
|5|category|text|yes|NULL|
|6|bio|text|yes|NULL|
|7|public_link|text|no|NULL|
|8|location_label|text|no|NULL|
|9|status|text|yes|'submitted'::text|
|10|reviewer_user_id|uuid|no|NULL|
|11|reviewed_at|timestamp with time zone|no|NULL|
|12|created_at|timestamp with time zone|yes|now()|
|13|updated_at|timestamp with time zone|yes|now()|

## public.kp_creator_members
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|creator_id|uuid|yes|NULL|
|2|user_id|uuid|yes|NULL|
|3|membership_role|text|yes|'owner'::text|
|4|status|text|yes|'active'::text|
|5|created_at|timestamp with time zone|yes|now()|

## public.kp_creators
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|slug|text|yes|NULL|
|3|display_name|text|yes|NULL|
|4|bio|text|no|NULL|
|5|status|text|yes|'pending'::text|
|6|created_at|timestamp with time zone|yes|now()|
|7|updated_at|timestamp with time zone|yes|now()|

## Capture scope
Eight relations in this batch. The three remaining marketplace relations (kp_products, kp_product_variants, kp_variant_inventory) are captured separately in batch 11B. No business row data queried. This is a column catalogue, not the complete schema export.
