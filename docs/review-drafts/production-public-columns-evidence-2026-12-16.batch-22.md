# Production public-column catalogue — batch 22

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: `public.kp_creators` and `public.kp_products`; catalogue metadata only.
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
  and c.relname in ('kp_creators','kp_products')
  and a.attnum>0 and not a.attisdropped
order by c.relname,a.attnum;
```

## Exact returned rows

| Relation | # | Column | Type | NOT NULL | Default |
|---|---:|---|---|---|---|
| kp_creators | 1 | id | uuid | yes | gen_random_uuid() |
| kp_creators | 2 | slug | text | yes | — |
| kp_creators | 3 | display_name | text | yes | — |
| kp_creators | 4 | bio | text | no | — |
| kp_creators | 5 | status | text | yes | 'pending'::text |
| kp_creators | 6 | created_at | timestamp with time zone | yes | now() |
| kp_creators | 7 | updated_at | timestamp with time zone | yes | now() |
| kp_products | 1 | id | uuid | yes | gen_random_uuid() |
| kp_products | 2 | creator_id | uuid | yes | — |
| kp_products | 3 | category_id | uuid | no | — |
| kp_products | 4 | title | text | yes | — |
| kp_products | 5 | slug | text | yes | — |
| kp_products | 6 | description | text | yes | ''::text |
| kp_products | 7 | price_kes | bigint | yes | — |
| kp_products | 8 | status | text | yes | 'draft'::text |
| kp_products | 9 | condition | text | no | — |
| kp_products | 10 | created_at | timestamp with time zone | yes | now() |
| kp_products | 11 | updated_at | timestamp with time zone | yes | now() |

## Additional returned metadata

- Identity and generated markers were null for all 18 rows.
- Text columns use the database default collation.
- No `currency` column exists in the returned `kp_products` catalogue rows.
- This batch is complete for these two relations and this query scope only.

## Completeness boundary

This is a column-catalogue capture, not full relation DDL. Constraints, indexes, policies, triggers, grants, dependencies and relation options must be joined from their separate raw exports and reconciled. No SHA-256 is asserted.