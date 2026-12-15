# Production column catalogue — batch 11B (2026-12-15)

Read-only pg_attribute/pg_attrdef output persisted for the three remaining marketplace relations. Null defaults are represented as NULL. No identity or generated columns were returned.

## public.kp_product_variants
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|product_id|uuid|yes|NULL|
|3|creator_id|uuid|yes|NULL|
|4|sku|text|no|NULL|
|5|size_label|text|no|NULL|
|6|color_label|text|no|NULL|
|7|attributes|jsonb|yes|'{}'::jsonb|
|8|price_override_kes|bigint|no|NULL|
|9|created_at|timestamp with time zone|yes|now()|
|10|updated_at|timestamp with time zone|yes|now()|

## public.kp_products
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|id|uuid|yes|gen_random_uuid()|
|2|creator_id|uuid|yes|NULL|
|3|category_id|uuid|no|NULL|
|4|title|text|yes|NULL|
|5|slug|text|yes|NULL|
|6|description|text|yes|''::text|
|7|price_kes|bigint|yes|NULL|
|8|status|text|yes|'draft'::text|
|9|condition|text|no|NULL|
|10|created_at|timestamp with time zone|yes|now()|
|11|updated_at|timestamp with time zone|yes|now()|

## public.kp_variant_inventory
| Ordinal | Column | Type | NOT NULL | Default |
|---:|---|---|---|---|
|1|variant_id|uuid|yes|NULL|
|2|quantity_on_hand|integer|yes|0|
|3|quantity_reserved|integer|yes|0|
|4|updated_at|timestamp with time zone|yes|now()|

## Capture scope and limitations
This batch covers the three marketplace relations not included in batch 11A. Combined batches 11A and 11B represent all 11 scoped kp_* relations' column catalogues as returned by the bounded production queries. Collation metadata was not present in the returned result set. Constraints, indexes, policies, triggers, grants and dependencies remain separate evidence streams.

Important verified fact: `public.kp_products` has `price_kes bigint NOT NULL`; no `currency` column exists in this production relation definition. Variant inventory remains keyed by `variant_id` and must not be replaced by a product-level stock model.

No production writes or candidate SQL changes were made.
