# Production extension-owned dependency members — batch 003

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: pg_depend extension membership (deptype e), ordered extension/catalog/OID/subobject; LIMIT 10 OFFSET 20.
- Ten rows returned, all pg_net 0.20.4 in extension schema extensions.

| Extension | Version | Schema | Member catalog | Member OID | subobject | deptype |
|---|---|---|---|---:|---:|---|
| pg_net | 0.20.4 | extensions | pg_proc | 18584 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18592 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18593 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18594 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18595 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18596 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18597 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18598 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18599 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18600 | 0 | e |

## Query

```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 d.classid::regclass::text as member_catalog,d.objid as member_object_oid,
 d.objsubid as member_subobject_id,d.deptype as dependency_type
from pg_extension e join pg_depend d
 on d.refclassid='pg_extension'::regclass and d.refobjid=e.oid and d.deptype='e'
left join pg_namespace n on n.oid=e.extnamespace
order by e.extname,d.classid::regclass::text,d.objid,d.objsubid
limit 10 offset 20;
```

## Limitations

- Third bounded page only; complete extension member inventory remains pending.
- OIDs are local to this database. Reconcile names, versions and member identities against the protected schema export.
- No production writes, grants, revokes or candidate migrations were executed.
