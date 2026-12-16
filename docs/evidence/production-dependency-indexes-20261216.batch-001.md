# Production index definitions and dependencies — batch 001

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: indexes on kp_*/shop_* relations, sorted by schema/table/index; LIMIT 10 OFFSET 0.
- Catalogs: pg_index, pg_class, pg_namespace, pg_depend.
- All index owners in this page: postgres.

| Table | Index | Definition | deptype | Referenced catalog | Referenced OID |
|---|---|---|---|---|---:|
| private.kp_creator_application_notes | kp_creator_application_notes_pkey | CREATE UNIQUE INDEX kp_creator_application_notes_pkey ON private.kp_creator_application_notes USING btree (id) | i | pg_constraint | 22163 |
| private.kp_inventory_events | kp_inventory_events_pkey | CREATE UNIQUE INDEX kp_inventory_events_pkey ON private.kp_inventory_events USING btree (id) | i | pg_constraint | 22302 |
| private.kp_inventory_events | kp_inventory_events_variant_idx | CREATE INDEX kp_inventory_events_variant_idx ON private.kp_inventory_events USING btree (variant_id, created_at DESC) | a | pg_class | 22293 |
| private.kp_inventory_events | kp_inventory_events_variant_idx | CREATE INDEX kp_inventory_events_variant_idx ON private.kp_inventory_events USING btree (variant_id, created_at DESC) | a | pg_class | 22293 |
| private.kp_marketplace_admins | kp_marketplace_admins_pkey | CREATE UNIQUE INDEX kp_marketplace_admins_pkey ON private.kp_marketplace_admins USING btree (user_id) | i | pg_constraint | 22111 |
| private.kp_marketplace_audit | kp_marketplace_audit_entity_idx | CREATE INDEX kp_marketplace_audit_entity_idx ON private.kp_marketplace_audit USING btree (entity_type, entity_id, created_at DESC) | a | pg_class | 22174 |
| private.kp_marketplace_audit | kp_marketplace_audit_entity_idx | CREATE INDEX kp_marketplace_audit_entity_idx ON private.kp_marketplace_audit USING btree (entity_type, entity_id, created_at DESC) | a | pg_class | 22174 |
| private.kp_marketplace_audit | kp_marketplace_audit_entity_idx | CREATE INDEX kp_marketplace_audit_entity_idx ON private.kp_marketplace_audit USING btree (entity_type, entity_id, created_at DESC) | a | pg_class | 22174 |
| private.kp_marketplace_audit | kp_marketplace_audit_pkey | CREATE UNIQUE INDEX kp_marketplace_audit_pkey ON private.kp_marketplace_audit USING btree (id) | i | pg_constraint | 22183 |
| private.shop_checkout_rate_limits | shop_checkout_rate_limits_pkey | CREATE UNIQUE INDEX shop_checkout_rate_limits_pkey ON private.shop_checkout_rate_limits USING btree (ip_hash) | i | pg_constraint | 21775 |

## Query

```sql
select ns.nspname as schema_name,t.relname as table_name,i.relname as index_name,
 pg_get_userbyid(i.relowner) as index_owner,pg_get_indexdef(i.oid) as index_definition,
 d.deptype as dependency_type,d.refclassid::regclass::text as referenced_catalog,
 d.refobjid as referenced_object_oid
from pg_index x join pg_class t on t.oid=x.indrelid
join pg_namespace ns on ns.oid=t.relnamespace
join pg_class i on i.oid=x.indexrelid
left join pg_depend d on d.classid='pg_class'::regclass and d.objid=i.oid
where left(t.relname,3)='kp_' or left(t.relname,5)='shop_'
order by ns.nspname,t.relname,i.relname limit 10 offset 0;
```

## Notes

- Duplicate rows are retained as returned by the join; one index can have multiple dependency edges.
- deptype i links constraint-backed indexes to pg_constraint; deptype a links index columns to their owning table.
- OIDs are database-local and must not be used as stable identifiers in a reconstructed baseline.
- This is only the first ten rows. Continue bounded pages; reconcile definitions and constraints against the protected export.
- No production writes, grants, revokes or candidate migrations were executed.
