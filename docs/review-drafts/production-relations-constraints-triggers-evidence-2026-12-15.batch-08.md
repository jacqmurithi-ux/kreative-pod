# Production relation and trigger capture — batch 08 (2026-12-15)

Status: PARTIAL READ-ONLY CATALOGUE CAPTURE. Project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.0.003.

## Trigger

One non-internal trigger was returned for scoped marketplace relations:

- Table: `public.kp_product_variants`
- Trigger: `kp_variant_inventory_initialize`
- Definition: `CREATE TRIGGER kp_variant_inventory_initialize AFTER INSERT ON kp_product_variants FOR EACH ROW EXECUTE FUNCTION private.kp_initialize_variant_inventory()`
- Function owner: postgres
- Function SECURITY DEFINER: true
- Function config: `search_path=""`

## Relation/column catalogue query

A bounded pg_attribute/pg_attrdef query returned column ordinal, name, exact formatted type, NOT NULL flag, default expression, identity/generated markers and collation for the 11 scoped marketplace relations. The result confirms:
- `public.kp_products` columns include `price_kes bigint NOT NULL`; there is no `currency` column.
- `public.kp_product_variants.price_override_kes` is nullable bigint.
- `public.kp_variant_inventory` is keyed by `variant_id uuid`, with `quantity_on_hand integer NOT NULL DEFAULT 0`, `quantity_reserved integer NOT NULL DEFAULT 0`, and `updated_at timestamptz NOT NULL DEFAULT now()`.
- `private.kp_marketplace_admins` has `user_id uuid`, `role text`, `active boolean NOT NULL DEFAULT true`, `created_at timestamptz NOT NULL DEFAULT now()`, and nullable `created_by uuid`.
- The full query returned 70+ column rows. This artifact records the key verified facts, not a full verbatim column manifest; the raw query response must be retained/exported separately before calling the baseline complete.

## Constraint catalogue query

A bounded pg_constraint query returned the exact definitions for all scoped constraints. It confirmed:
- `kp_marketplace_admins_role_check` allows operations, finance, moderator, superadmin.
- Creator membership role check allows owner, manager, fulfilment.
- Product status check allows draft, pending_review, published, rejected, archived.
- Variant inventory primary key is `(variant_id)`.
- Inventory check enforces `quantity_reserved >= 0 AND quantity_reserved <= quantity_on_hand`.
- Inventory on-hand check enforces `quantity_on_hand >= 0`.
- Variant-to-product composite ownership FK remains `(product_id, creator_id) REFERENCES kp_products(id, creator_id) ON DELETE RESTRICT`.
- Inventory FK remains `variant_id REFERENCES kp_product_variants(id) ON DELETE RESTRICT`.
- All constraints in this returned result were marked validated.

The full constraint result included exact definitions for primary keys, unique constraints, checks and foreign keys across the scoped tables; it must be preserved verbatim in a complete baseline export. This summary is not a substitute for that export.

## Outstanding
- Persist verbatim complete column and constraint result sets.
- Capture exact index definitions, including predicates and expressions.
- Capture exact RLS policy expressions and per-table ACLs.
- Capture all trigger metadata, including enabled state and trigger function dependencies.
- Finish dependencies and reconstructable schema package.

No production writes or candidate SQL changes were made.
