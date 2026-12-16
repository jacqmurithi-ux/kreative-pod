# Production extension-owned dependency members — batch 002

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: pg_depend extension membership (deptype e), ordered extension/catalog/OID/subobject; LIMIT 10 OFFSET 10.
- Ten rows returned. Extension versions and schemas preserved.

| Extension | Version | Extension schema | Member catalog | Member OID | subobject | deptype |
|---|---|---|---|---:|---:|---|
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18558 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18568 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_type | 18525 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_type | 18526 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_type | 18544 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_type | 18545 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_class | 18577 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_class | 18578 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_class | 18585 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_namespace | 18573 | 0 | e |

## Query

```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 d.classid::regclass::text as member_catalog,d.objid as member_object_oid,
 d.objsubid as member_subobject_id,d.deptype as dependency_type
from pg_extension e join pg_depend d
 on d.refclassid='pg_extension'::regclass and d.refobjid=e.oid and d.deptype='e'
left join pg_namespace n on n.oid=e.extnamespace
order by e.extname,d.classid::regclass::text,d.objid,d.objsubid
limit 10 offset 10;
```

## Limitations

- This is page 2 of the extension membership inventory, not a complete manifest.
- Extension member OIDs are database-local; reconcile object identities and versions with the protected PostgreSQL 17.11 export.
- Do not independently recreate extension-owned objects in an application migration.
- No production writes, grants, revokes or candidate migrations were executed.
