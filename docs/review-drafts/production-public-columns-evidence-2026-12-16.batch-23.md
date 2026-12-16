# Production public-column catalogue — batch 23

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: `public.kp_product_variants` and `public.kp_variant_inventory`; catalogue metadata only.
- Query was read-only; no application rows queried.

## Exact query

```sql
select c.relname table_name,a.attnum ordinal_position,a.attname column_name,
       format_type(a.atttypid,a.atttypmod) data_type,a.attnotnull not_null,
       pg_get_expr(d.adbin,d.adrelid) default_expression,
       nullif(a.attidentity,'') identity_kind,
       nullif(a.attgenerated,'') generated_kind,
       coalesce(coll.collname,'') collation_name
from pg_attribute a
join pg_class c on c.oid=a.attrelid
join pg_namespace n on n.oid=c.relnamespace
left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
left join pg_collation coll on coll.oid=a.attcollation
where n.nspname='public'
  and c.relname in ('kp_product_variants','kp_variant_inventory')
  and a.attnum>0 and not a.attisdropped
order by c.relname,a.attnum;
```

## Exact returned rows

| Relation | # | Column | Type | NOT NULL | Default |
|---|---:|---|---|---|---|
| kp_product_variants | 1 | id | uuid | yes | gen_random_uuid() |
| kp_product_variants | 2 | product_id | uuid | yes | — |
| kp_product_variants | 3 | creator_id | uuid | yes | — |
| kp_product_variants | 4 | sku | text | no | — |
| kp_product_variants | 5 | size_label | text | no | — |
| kp_product_variants | 6 | color_label | text | no | — |
| kp_product_variants | 7 | attributes | jsonb | yes | '{}'::jsonb |
| kp_product_variants | 8 | price_override_kes | bigint | no | — |
| kp_product_variants | 9 | created_at | timestamp with time zone | yes | now() |
| kp_product_variants | 10 | updated_at | timestamp with time zone | yes | now() |
| kp_variant_inventory | 1 | variant_id | uuid | yes | — |
| kp_variant_inventory | 2 | quantity_on_hand | integer | yes | 0 |
| kp_variant_inventory | 3 | quantity_reserved | integer | yes | 0 |
| kp_variant_inventory | 4 | updated_at | timestamp with time zone | yes | now() |

## Additional returned metadata

- Identity and generated markers were null for all 14 rows.
- Text columns use the database default collation.
- `kp_variant_inventory.variant_id` has no default and is the inventory row key as established by the captured constraint evidence.
- This batch is complete for these two relations and this query scope only.

## Completeness boundary

This is a column-catalogue capture, not full relation DDL. It must be joined with exact constraints, indexes, policies, triggers, grants and dependencies. No SHA-256 is asserted.