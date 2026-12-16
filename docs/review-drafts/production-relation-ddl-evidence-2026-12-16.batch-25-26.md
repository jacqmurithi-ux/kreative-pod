# Production relation DDL catalogue — batches 25 and 26

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Scope: six remaining marketplace relations.
- Source: read-only PostgreSQL catalogue queries; no application rows queried.
- All six relations are owned by `postgres`, have RLS enabled and FORCE RLS disabled.

## Query shape

For each relation, the query captured:
- `pg_get_constraintdef(..., true)` for every constraint and validation status.
- Full `pg_get_indexdef(...)` output for every index.
- RLS policy command, permissiveness, role OIDs, USING and WITH CHECK expressions.
- Non-internal trigger definitions and enabled state.
- Relation owner and RLS flags.

## Batch 25 — public.kp_creators

Constraints (all validated):
- `kp_creators_display_name_check`: CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 120)
- `kp_creators_pkey`: PRIMARY KEY (id)
- `kp_creators_slug_check`: CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)
- `kp_creators_slug_key`: UNIQUE (slug)
- `kp_creators_status_check`: CHECK (status = ANY (ARRAY['pending'::text, 'active'::text, 'suspended'::text, 'closed'::text]))

Full indexes:
```sql
CREATE UNIQUE INDEX kp_creators_pkey ON public.kp_creators USING btree (id);
CREATE UNIQUE INDEX kp_creators_slug_key ON public.kp_creators USING btree (slug);
```

Policies:
- `kp_creator_member_read`: SELECT, role OID 16481; USING `(private.kp_is_creator_member(id) OR ( SELECT private.kp_is_marketplace_admin() AS kp_is_marketplace_admin))`.
- `kp_creators_public_active_read`: SELECT, role OIDs 16480 and 16481; USING `(status = 'active'::text)`.

No non-internal triggers.

## Batch 25 — public.kp_products

Constraints (all validated):
- `kp_products_category_id_fkey`: FOREIGN KEY (category_id) REFERENCES kp_categories(id) ON DELETE SET NULL
- `kp_products_condition_check`: CHECK (condition = ANY (ARRAY['new'::text, 'used'::text, 'made_to_order'::text]))
- `kp_products_creator_id_fkey`: FOREIGN KEY (creator_id) REFERENCES kp_creators(id) ON DELETE RESTRICT
- `kp_products_creator_id_slug_key`: UNIQUE (creator_id, slug)
- `kp_products_description_check`: CHECK (char_length(description) <= 5000)
- `kp_products_id_creator_id_key`: UNIQUE (id, creator_id)
- `kp_products_pkey`: PRIMARY KEY (id)
- `kp_products_price_kes_check`: CHECK (price_kes >= 0)
- `kp_products_slug_check`: CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text)
- `kp_products_status_check`: CHECK (status = ANY (ARRAY['draft'::text, 'pending_review'::text, 'published'::text, 'rejected'::text, 'archived'::text]))
- `kp_products_title_check`: CHECK (char_length(btrim(title)) >= 2 AND char_length(btrim(title)) <= 160)

Full indexes:
```sql
CREATE UNIQUE INDEX kp_products_creator_id_slug_key ON public.kp_products USING btree (creator_id, slug);
CREATE INDEX kp_products_creator_idx ON public.kp_products USING btree (creator_id, status);
CREATE INDEX kp_products_discovery_idx ON public.kp_products USING btree (status, category_id, created_at DESC);
CREATE UNIQUE INDEX kp_products_id_creator_id_key ON public.kp_products USING btree (id, creator_id);
CREATE UNIQUE INDEX kp_products_pkey ON public.kp_products USING btree (id);
```

Policies:
- `kp_products_creator_insert`: INSERT, role OID 16481; WITH CHECK `(private.kp_is_creator_member(creator_id) AND (status = 'draft'::text))`.
- `kp_products_creator_read`: SELECT, role OID 16481; USING creator membership OR marketplace admin OR published product belonging to active creator.
- `kp_products_creator_update`: UPDATE, role OID 16481; USING and WITH CHECK creator membership OR marketplace admin.
- `kp_products_public_catalogue_read`: SELECT, role OIDs 16480 and 16481; USING published product belonging to active creator.

No non-internal triggers.

## Batch 25 — public.kp_product_variants

Constraints (all validated):
- `kp_product_variants_attributes_check`: CHECK (jsonb_typeof(attributes) = 'object'::text)
- `kp_product_variants_id_product_id_creator_id_key`: UNIQUE (id, product_id, creator_id)
- `kp_product_variants_pkey`: PRIMARY KEY (id)
- `kp_product_variants_price_override_kes_check`: CHECK (price_override_kes IS NULL OR price_override_kes >= 0)
- `kp_product_variants_product_id_creator_id_fkey`: FOREIGN KEY (product_id, creator_id) REFERENCES kp_products(id, creator_id) ON DELETE RESTRICT

Full indexes:
```sql
CREATE UNIQUE INDEX kp_product_variants_id_product_id_creator_id_key ON public.kp_product_variants USING btree (id, product_id, creator_id);
CREATE UNIQUE INDEX kp_product_variants_pkey ON public.kp_product_variants USING btree (id);
CREATE UNIQUE INDEX kp_variant_combination_unique ON public.kp_product_variants USING btree (product_id, COALESCE(lower(btrim(size_label)), ''::text), COALESCE(lower(btrim(color_label)), ''::text), attributes);
CREATE UNIQUE INDEX kp_variant_sku_unique ON public.kp_product_variants USING btree (creator_id, lower(sku)) WHERE ((sku IS NOT NULL) AND (btrim(sku) <> ''::text));
```

Policies:
- `kp_variants_creator_insert`: INSERT, role OID 16481; WITH CHECK creator membership and matching product owned by creator in draft/pending_review status.
- `kp_variants_creator_read`: SELECT, role OID 16481; USING creator membership or marketplace admin.
- `kp_variants_creator_update`: UPDATE, role OID 16481; USING creator membership or marketplace admin; WITH CHECK same authorization plus matching product in draft/pending_review/rejected status.
- `kp_variants_public_catalogue_read`: SELECT, role OIDs 16480 and 16481; USING matching published product belonging to active creator.

Trigger:
```sql
CREATE TRIGGER kp_variant_inventory_initialize AFTER INSERT ON kp_product_variants FOR EACH ROW EXECUTE FUNCTION private.kp_initialize_variant_inventory();
```
Enabled state: `O` (origin).

## Batch 26 — public.kp_variant_inventory

Constraints (all validated):
- `kp_variant_inventory_check`: CHECK (quantity_reserved >= 0 AND quantity_reserved <= quantity_on_hand)
- `kp_variant_inventory_pkey`: PRIMARY KEY (variant_id)
- `kp_variant_inventory_quantity_on_hand_check`: CHECK (quantity_on_hand >= 0)
- `kp_variant_inventory_variant_id_fkey`: FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT

Full index:
```sql
CREATE UNIQUE INDEX kp_variant_inventory_pkey ON public.kp_variant_inventory USING btree (variant_id);
```

Policies:
- `kp_inventory_creator_read`: SELECT, role OID 16481; USING inventory variant belongs to a creator member OR marketplace admin.
- `kp_inventory_public_catalogue_read`: SELECT, role OIDs 16480 and 16481; USING variant belongs to published product and active creator.

No non-internal triggers.

## Batch 26 — private.kp_marketplace_audit

Constraints (all validated):
- `kp_marketplace_audit_actor_user_id_fkey`: FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT
- `kp_marketplace_audit_pkey`: PRIMARY KEY (id)

Full indexes:
```sql
CREATE INDEX kp_marketplace_audit_entity_idx ON private.kp_marketplace_audit USING btree (entity_type, entity_id, created_at DESC);
CREATE UNIQUE INDEX kp_marketplace_audit_pkey ON private.kp_marketplace_audit USING btree (id);
```

Policies: none returned. Non-internal triggers: none returned.

## Batch 26 — private.kp_inventory_events

Constraints (all validated):
- `kp_inventory_events_actor_user_id_fkey`: FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT
- `kp_inventory_events_event_type_check`: CHECK (event_type = ANY (ARRAY['opening'::text, 'restock'::text, 'reserve'::text, 'release'::text, 'sale'::text, 'adjustment'::text, 'return'::text]))
- `kp_inventory_events_pkey`: PRIMARY KEY (id)
- `kp_inventory_events_variant_id_fkey`: FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT

Full indexes:
```sql
CREATE INDEX kp_inventory_events_variant_idx ON private.kp_inventory_events USING btree (variant_id, created_at DESC);
CREATE UNIQUE INDEX kp_inventory_events_pkey ON private.kp_inventory_events USING btree (id);
```

Policies: none returned. Non-internal triggers: none returned.

## Verification limits

- This is a structured relation catalogue capture, not a complete CREATE TABLE script or pg_dump archive.
- Policy role OIDs 16480 and 16481 still require exact resolution to role names from the live role catalogue.
- Query output for the policy expressions on products and variants was returned with multiline SQL expressions; the abbreviated prose above preserves their conditions but not every whitespace byte. A verbatim machine-readable raw result artifact is still needed for byte-exact reconstruction.
- ACLs/default privileges, function bodies and definitions, dependency classes and external Auth/storage dependencies remain separate work.
- No production data was queried or exported.
- No SHA-256 checksum is asserted. No candidate SQL or production object was changed.