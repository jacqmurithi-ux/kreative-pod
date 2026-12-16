# Production index definitions and dependencies — batch 003

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: indexes on kp_*/shop_* relations; sorted schema/table/index; LIMIT 10 OFFSET 20.
- Catalogs: pg_index, pg_class, pg_namespace, pg_depend.
- Ten dependency rows returned; duplicate index rows retained where pg_depend returned multiple edges.

| Table | Index | Owner | Definition | deptype | Referenced catalog | Referenced OID |
|---|---|---|---|---|---|---:|
| public.kp_creators | kp_creators_pkey | postgres | CREATE UNIQUE INDEX kp_creators_pkey ON public.kp_creators USING btree (id) | i | pg_constraint | 22076 |
| public.kp_creators | kp_creators_slug_key | postgres | CREATE UNIQUE INDEX kp_creators_slug_key ON public.kp_creators USING btree (slug) | i | pg_constraint | 22078 |
| public.kp_product_variants | kp_product_variants_id_product_id_creator_id_key | postgres | CREATE UNIQUE INDEX kp_product_variants_id_product_id_creator_id_key ON public.kp_product_variants USING btree (id, product_id, creator_id) | i | pg_constraint | 22270 |
| public.kp_product_variants | kp_product_variants_pkey | postgres | CREATE UNIQUE INDEX kp_product_variants_pkey ON public.kp_product_variants USING btree (id) | i | pg_constraint | 22268 |
| public.kp_product_variants | kp_variant_combination_unique | postgres | CREATE UNIQUE INDEX kp_variant_combination_unique ON public.kp_product_variants USING btree (product_id, COALESCE(lower(btrim(size_label)), ''::text), COALESCE(lower(btrim(color_label)), ''::text), attributes) | a | pg_class | 22256 |
| public.kp_product_variants | kp_variant_combination_unique | postgres | CREATE UNIQUE INDEX kp_variant_combination_unique ON public.kp_product_variants USING btree (product_id, COALESCE(lower(btrim(size_label)), ''::text), COALESCE(lower(btrim(color_label)), ''::text), attributes) | a | pg_class | 22256 |
| public.kp_product_variants | kp_variant_combination_unique | postgres | CREATE UNIQUE INDEX kp_variant_combination_unique ON public.kp_product_variants USING btree (product_id, COALESCE(lower(btrim(size_label)), ''::text), COALESCE(lower(btrim(color_label)), ''::text), attributes) | a | pg_class | 22256 |
| public.kp_product_variants | kp_variant_sku_unique | postgres | CREATE UNIQUE INDEX kp_variant_sku_unique ON public.kp_product_variants USING btree (creator_id, lower(sku)) WHERE ((sku IS NOT NULL) AND (btrim(sku) <> ''::text)) | a | pg_class | 22256 |
| public.kp_product_variants | kp_variant_sku_unique | postgres | CREATE UNIQUE INDEX kp_variant_sku_unique ON public.kp_product_variants USING btree (creator_id, lower(sku)) WHERE ((sku IS NOT NULL) AND (btrim(sku) <> ''::text)) | a | pg_class | 22256 |

## Query

```sql
select ns.nspname,c.relname,i.relname,pg_get_userbyid(i.relowner),
 pg_get_indexdef(i.oid),d.deptype,d.refclassid::regclass::text,d.refobjid
from pg_index x join pg_class t on t.oid=x.indrelid
join pg_namespace ns on ns.oid=t.relnamespace join pg_class i on i.oid=x.indexrelid
left join pg_depend d on d.classid='pg_class'::regclass and d.objid=i.oid
where left(t.relname,3)='kp_' or left(t.relname,5)='shop_'
order by ns.nspname,t.relname,i.relname limit 10 offset 20;
```

## Limitations

- Duplicate rows mean this page is not a count of unique indexes. Retain edge-level data and derive unique object identities separately during reconciliation.
- OIDs are database-local. Match by qualified index/table identity and normalized definition in the protected export.
- Bounded page only; continue OFFSET 30.
- No production writes, grants, revokes or candidate migrations were executed.
