# Production extension-owned dependency members — batch 001

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: extension membership edges from pg_depend, LIMIT 10 OFFSET 0.
- Dependency type e indicates extension membership. The returned rows all belong to pg_cron 1.6.4 installed in pg_catalog.

| Extension | Version | Extension schema | Member catalog | Member OID | subobject | deptype |
|---|---|---|---|---:|---:|---|
| pg_cron | 1.6.4 | pg_catalog | pg_class | 18523 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_class | 18524 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_class | 18542 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_class | 18543 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_namespace | 18522 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18537 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18538 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18539 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18556 | 0 | e |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | 18557 | 0 | e |

## Query

```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 d.classid::regclass::text as member_catalog,d.objid as member_object_oid,
 d.objsubid as member_subobject_id,d.deptype as dependency_type
from pg_extension e
join pg_depend d on d.refclassid='pg_extension'::regclass
 and d.refobjid=e.oid and d.deptype='e'
left join pg_namespace n on n.oid=e.extnamespace
order by e.extname,d.classid::regclass::text,d.objid,d.objsubid
limit 10 offset 0;
```

## Limitations

- This is only the first ten extension membership rows; it is not a complete extension-member manifest.
- OIDs are database-local. Reconcile extension names, versions, member object identities and schema against the protected PostgreSQL 17.11 export.
- Extension-owned objects should not be recreated as ordinary application objects in a forward-only delta.
- No production writes, grants, revokes or candidate migrations were executed.
