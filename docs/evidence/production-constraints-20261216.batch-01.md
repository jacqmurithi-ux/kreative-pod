# Production constraint definitions — bounded batch 01

- Captured: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Method: read-only catalog query via Supabase SQL connector.
- Scope: first 30 rows ordered by schema, relation and constraint name, offset 0.
- Important: this is explicitly a partial page, not a complete constraint manifest. The query output was limited to 30 rows; additional pages must be captured before claiming completeness.
- Relation owner is reported because PostgreSQL `pg_constraint` does not expose a `conowner` column. Constraint ownership follows the owning relation; the failed initial query using `con.conowner` was corrected without modifying production.

## Query

```sql
select
  n.nspname as schema_name,
  c.relname as relation_name,
  con.conname as constraint_name,
  con.contype as constraint_type_code,
  con.convalidated as validated,
  pg_get_userbyid(c.relowner) as relation_owner,
  pg_get_constraintdef(con.oid,true) as definition
from pg_constraint con
join pg_class c on c.oid=con.conrelid
join pg_namespace n on n.oid=c.relnamespace
where left(c.relname,3)='kp_' or left(c.relname,5)='shop_'
order by n.nspname,c.relname,con.conname
limit 30 offset 0;
```

## Returned constraints (30)

| Schema | Relation | Constraint | Type | Validated | Owner | Definition |
|---|---|---|---|---|---|---|
| private | kp_creator_application_notes | kp_creator_application_notes_application_id_fkey | f | yes | postgres | FOREIGN KEY (application_id) REFERENCES kp_creator_applications(id) ON DELETE RESTRICT |
| private | kp_creator_application_notes | kp_creator_application_notes_note_check | c | yes | postgres | CHECK (char_length(btrim(note)) >= 1 AND char_length(btrim(note)) <= 2000) |
| private | kp_creator_application_notes | kp_creator_application_notes_pkey | p | yes | postgres | PRIMARY KEY (id) |
| private | kp_creator_application_notes | kp_creator_application_notes_reviewer_user_id_fkey | f | yes | postgres | FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| private | kp_inventory_events | kp_inventory_events_actor_user_id_fkey | f | yes | postgres | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| private | kp_inventory_events | kp_inventory_events_event_type_check | c | yes | postgres | CHECK (event_type = ANY (ARRAY['opening'::text, 'restock'::text, 'reserve'::text, 'release'::text, 'sale'::text, 'adjustment'::text, 'return'::text])) |
| private | kp_inventory_events | kp_inventory_events_pkey | p | yes | postgres | PRIMARY KEY (id) |
| private | kp_inventory_events | kp_inventory_events_variant_id_fkey | f | yes | postgres | FOREIGN KEY (variant_id) REFERENCES kp_product_variants(id) ON DELETE RESTRICT |
| private | kp_marketplace_admins | kp_marketplace_admins_created_by_fkey | f | yes | postgres | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE RESTRICT |
| private | kp_marketplace_admins | kp_marketplace_admins_pkey | p | yes | postgres | PRIMARY KEY (user_id) |
| private | kp_marketplace_admins | kp_marketplace_admins_role_check | c | yes | postgres | CHECK (role = ANY (ARRAY['operations'::text, 'finance'::text, 'moderator'::text, 'superadmin'::text])) |
| private | kp_marketplace_admins | kp_marketplace_admins_user_id_fkey | f | yes | postgres | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| private | kp_marketplace_audit | kp_marketplace_audit_actor_user_id_fkey | f | yes | postgres | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| private | kp_marketplace_audit | kp_marketplace_audit_pkey | p | yes | postgres | PRIMARY KEY (id) |
| private | shop_checkout_rate_limits | shop_checkout_rate_limits_ip_hash_check | c | yes | postgres | CHECK (length(ip_hash) = 64) |
| private | shop_checkout_rate_limits | shop_checkout_rate_limits_pkey | p | yes | postgres | PRIMARY KEY (ip_hash) |
| private | shop_checkout_rate_limits | shop_checkout_rate_limits_request_count_check | c | yes | postgres | CHECK (request_count >= 1 AND request_count <= 1000) |
| public | kp_categories | kp_categories_name_check | c | yes | postgres | CHECK (char_length(btrim(name)) >= 2 AND char_length(btrim(name)) <= 80) |
| public | kp_categories | kp_categories_parent_id_fkey | f | yes | postgres | FOREIGN KEY (parent_id) REFERENCES kp_categories(id) ON DELETE RESTRICT |
| public | kp_categories | kp_categories_pkey | p | yes | postgres | PRIMARY KEY (id) |
| public | kp_categories | kp_categories_slug_check | c | yes | postgres | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text) |
| public | kp_categories | kp_categories_slug_key | u | yes | postgres | UNIQUE (slug) |
| public | kp_creator_applications | kp_creator_applications_applicant_user_id_fkey | f | yes | postgres | FOREIGN KEY (applicant_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| public | kp_creator_applications | kp_creator_applications_applicant_user_id_key | u | yes | postgres | UNIQUE (applicant_user_id) |
| public | kp_creator_applications | kp_creator_applications_bio_check | c | yes | postgres | CHECK (char_length(btrim(bio)) >= 20 AND char_length(btrim(bio)) <= 1200) |
| public | kp_creator_applications | kp_creator_applications_business_name_check | c | yes | postgres | CHECK (business_name IS NULL OR char_length(btrim(business_name)) <= 120) |
| public | kp_creator_applications | kp_creator_applications_category_check | c | yes | postgres | CHECK (char_length(btrim(category)) >= 2 AND char_length(btrim(category)) <= 80) |
| public | kp_creator_applications | kp_creator_applications_check | c | yes | postgres | CHECK (status = 'submitted'::text AND reviewer_user_id IS NULL AND reviewed_at IS NULL OR (status = ANY (ARRAY['under_review'::text, 'approved'::text, 'rejected'::text, 'withdrawn'::text])) AND reviewer_user_id IS NOT NULL AND reviewed_at IS NOT NULL) |
| public | kp_creator_applications | kp_creator_applications_display_name_check | c | yes | postgres | CHECK (char_length(btrim(display_name)) >= 2 AND char_length(btrim(display_name)) <= 100) |
| public | kp_creator_applications | kp_creator_applications_location_label_check | c | yes | postgres | CHECK (location_label IS NULL OR char_length(btrim(location_label)) <= 120) |

## Immediate notes

- All 30 returned constraints report validated.
- Type codes: `f` foreign key, `c` check, `p` primary key, `u` unique.
- Cross-schema references include `auth.users`; marketplace private relations reference public marketplace relations.
- This page does not capture the remaining constraints, index definitions, constraint deferrability, trigger dependencies, or complete FK graph.
- No production DDL/DML was executed.
