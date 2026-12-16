# Production catalogue raw capture — batch 20 (partial)

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL baseline reported by prior project inspection: 17.11.0.003
- Branch: `fix/production-baseline-reconciliation`
- Scope: catalogue metadata only; no application rows queried.
- Safety: read-only SELECT statements only.

## Query A — relation ownership, RLS and ACL metadata

```sql
select n.nspname as schema_name, c.relname, c.relkind,
       pg_get_userbyid(c.relowner) owner_name,
       c.relrowsecurity, c.relforcerowsecurity,
       c.reloptions, obj_description(c.oid,'pg_class') comment,
       c.relacl::text acl
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
where (n.nspname='public' and c.relname in
 ('kp_categories','kp_creator_applications','kp_creator_members',
  'kp_creators','kp_products','kp_product_variants','kp_variant_inventory'))
   or (n.nspname='private' and c.relname in
 ('kp_marketplace_admins','kp_creator_application_notes',
  'kp_marketplace_audit','kp_inventory_events'))
order by n.nspname,c.relname;
```

## Query B — exact column catalogue fields

```sql
select n.nspname schema_name,c.relname table_name,a.attnum ordinal_position,
       a.attname column_name,format_type(a.atttypid,a.atttypmod) data_type,
       a.attnotnull not_null,pg_get_expr(d.adbin,d.adrelid) default_expression,
       a.attidentity identity_kind,a.attgenerated generated_kind,
       coll.collname collation_name
from pg_attribute a
join pg_class c on c.oid=a.attrelid
join pg_namespace n on n.oid=c.relnamespace
left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
left join pg_collation coll on coll.oid=a.attcollation
where a.attnum>0 and not a.attisdropped and
 ((n.nspname='public' and c.relname in
  ('kp_categories','kp_creator_applications','kp_creator_members',
   'kp_creators','kp_products','kp_product_variants','kp_variant_inventory'))
  or
  (n.nspname='private' and c.relname in
  ('kp_marketplace_admins','kp_creator_application_notes',
   'kp_marketplace_audit','kp_inventory_events')))
order by n.nspname,c.relname,a.attnum;
```

## Captured relation-level result

The relation query returned 11 ordinary tables, all owned by `postgres`, all with RLS enabled and FORCE RLS disabled.

Private relations (all owner-only ACL):
- `private.kp_creator_application_notes`
- `private.kp_inventory_events`
- `private.kp_marketplace_admins`
- `private.kp_marketplace_audit`

Public relations and captured ACL strings:
- `public.kp_categories`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,anon=r/postgres,authenticated=r/postgres}`
- `public.kp_creator_applications`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}`
- `public.kp_creator_members`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}`
- `public.kp_creators`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}`
- `public.kp_product_variants`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}`
- `public.kp_products`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}`
- `public.kp_variant_inventory`: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}`

## Captured exact column rows (private relations)

| Relation | Column order and type | Nullability / default |
|---|---|---|
| `private.kp_creator_application_notes` | `id uuid`; `application_id uuid`; `reviewer_user_id uuid`; `note text`; `created_at timestamptz` | All NOT NULL; `id gen_random_uuid()`; `created_at now()` |
| `private.kp_inventory_events` | `id uuid`; `variant_id uuid`; `event_type text`; `quantity_delta integer`; `reference_type text`; `reference_id uuid`; `actor_user_id uuid`; `reason text`; `created_at timestamptz` | First four NOT NULL; `created_at` NOT NULL DEFAULT `now()`; reference and actor fields nullable |
| `private.kp_marketplace_admins` | `user_id uuid`; `role text`; `active boolean`; `created_at timestamptz`; `created_by uuid` | user_id, role, active, created_at NOT NULL; active DEFAULT `true`; created_at DEFAULT `now()` |
| `private.kp_marketplace_audit` | `id uuid`; `actor_user_id uuid`; `action text`; `entity_type text`; `entity_id uuid`; `details jsonb`; `created_at timestamptz` | id, action, entity_type, details, created_at NOT NULL; id DEFAULT `gen_random_uuid()`; details DEFAULT `'{}'::jsonb`; created_at DEFAULT `now()` |

## Important known production facts

- `public.kp_products.price_kes` exists; a `currency` column was not present in the captured column catalogue.
- `public.kp_variant_inventory` uses `variant_id`, `quantity_on_hand`, `quantity_reserved`, `updated_at`. This remains the existing variant-level inventory authority.
- No production application data was exported.

## Completeness and integrity limitations

This artifact is a partial, bounded capture. The full public column result was returned by the SQL tool but exceeded the response output limit; the complete verbatim 11-relation column output has therefore NOT been preserved here. This document is not a reconstructable schema dump and is not the complete PostgreSQL baseline.

Not included or not independently verified in this batch: exact DDL for tables, constraints, indexes, policies, triggers, function source, sequence ownership/ACLs, all dependency classes, role inheritance/effective grants, and complete default ACL coverage.

No SHA-256 is asserted. No candidate SQL or production object was changed.