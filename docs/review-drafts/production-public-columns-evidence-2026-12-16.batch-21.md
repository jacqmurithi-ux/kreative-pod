# Production public-column catalogue — batch 21

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Scope: first three public marketplace relations; catalogue metadata only.
- Query: read-only SELECT from pg_attribute, pg_class, pg_namespace, pg_attrdef and pg_collation.
- No application rows queried.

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
  and c.relname in ('kp_categories','kp_creator_applications','kp_creator_members')
  and a.attnum>0 and not a.attisdropped
order by c.relname,a.attnum;
```

## Captured rows

| Relation | # | Column | Type | NOT NULL | Default |
|---|---:|---|---|---|---|
| kp_categories | 1 | id | uuid | yes | gen_random_uuid() |
| kp_categories | 2 | parent_id | uuid | no | — |
| kp_categories | 3 | name | text | yes | — |
| kp_categories | 4 | slug | text | yes | — |
| kp_categories | 5 | active | boolean | yes | true |
| kp_categories | 6 | sort_order | integer | yes | 0 |
| kp_creator_applications | 1 | id | uuid | yes | gen_random_uuid() |
| kp_creator_applications | 2 | applicant_user_id | uuid | yes | — |
| kp_creator_applications | 3 | display_name | text | yes | — |
| kp_creator_applications | 4 | business_name | text | no | — |
| kp_creator_applications | 5 | category | text | yes | — |
| kp_creator_applications | 6 | bio | text | yes | — |
| kp_creator_applications | 7 | public_link | text | no | — |
| kp_creator_applications | 8 | location_label | text | no | — |
| kp_creator_applications | 9 | status | text | yes | 'submitted'::text |
| kp_creator_applications | 10 | reviewer_user_id | uuid | no | — |
| kp_creator_applications | 11 | reviewed_at | timestamp with time zone | no | — |
| kp_creator_applications | 12 | created_at | timestamp with time zone | yes | now() |
| kp_creator_applications | 13 | updated_at | timestamp with time zone | yes | now() |
| kp_creator_members | 1 | creator_id | uuid | yes | — |
| kp_creator_members | 2 | user_id | uuid | yes | — |
| kp_creator_members | 3 | membership_role | text | yes | 'owner'::text |
| kp_creator_members | 4 | status | text | yes | 'active'::text |
| kp_creator_members | 5 | created_at | timestamp with time zone | yes | now() |

## Notes

- Identity and generated markers were null for all 24 rows.
- Text columns use the database default collation.
- UUID and non-collatable columns have no explicit collation.
- This batch is complete for the three named relations and the query scope above.
- It is not a full table DDL export; constraints, indexes, policies, triggers, grants and dependencies are captured separately and still require reconciliation.
- No SHA-256 is claimed in this artifact.