# Marketplace dependency manifest — relation group A1: public.kp_categories

Production PostgreSQL 17.11, 2026-12-16. Read-only catalog query. One root relation only; no truncation in returned 17-row result.

## Root identity
- Relation: public.kp_categories
- OID: 22203
- relkind: ordinary table
- Owner: postgres
- ACL: `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,anon=r/postgres,authenticated=r/postgres}`

## Bounded dependency query
```sql
with roots as (
 select c.oid,n.nspname,c.relname
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relname='kp_categories' and c.relkind in ('r','p')
), d as (
 select r.nspname||'.'||r.relname as root,
 d.deptype,d.classid,d.objid,d.objsubid,d.refclassid,d.refobjid,d.refobjsubid
 from roots r join pg_depend d
 on (d.refclassid='pg_class'::regclass and d.refobjid=r.oid)
 or (d.classid='pg_class'::regclass and d.objid=r.oid)
)
select root,deptype,pg_describe_object(classid,objid,objsubid) as dependent_object,
 pg_describe_object(refclassid,refobjid,refobjsubid) as referenced_object
from d order by dependent_object,referenced_object;
```

## Exact returned edges

| Dependency | Dependent object | Referenced object |
|---|---|---|
| a | constraint kp_categories_name_check | column name of table kp_categories |
| n | constraint kp_categories_name_check | column name of table kp_categories |
| n | constraint kp_categories_parent_id_fkey | column id of table kp_categories |
| a | constraint kp_categories_parent_id_fkey | column parent_id of table kp_categories |
| a | constraint kp_categories_pkey | column id of table kp_categories |
| n | constraint kp_categories_slug_check | column slug of table kp_categories |
| a | constraint kp_categories_slug_check | column slug of table kp_categories |
| a | constraint kp_categories_slug_key | column slug of table kp_categories |
| n | constraint kp_products_category_id_fkey | column id of table kp_categories |
| a | default value for column active | column active of table kp_categories |
| a | default value for column id | column id of table kp_categories |
| a | default value for column sort_order | column sort_order of table kp_categories |
| n | policy kp_categories_active_read | column active of table kp_categories |
| a | policy kp_categories_active_read | table kp_categories |
| n | table kp_categories | schema public |
| i | toast table pg_toast.pg_toast_22203 | table kp_categories |
| i | type kp_categories | table kp_categories |

## Scope
This is the catalog dependency set directly connected to the named relation as PostgreSQL exposes it through pg_depend. It is not the full transitive dependency closure for the marketplace. The FK edge identifies public.kp_products as a referencing relation. Function bodies may contain dependencies that PostgreSQL does not record as pg_depend edges; those require explicit source-reference analysis.

No production writes, grants, revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
