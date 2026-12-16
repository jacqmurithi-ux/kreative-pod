# Production extension-owned dependency members — batch 004

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: pg_depend extension membership (deptype e), ordered extension/catalog/OID/subobject; LIMIT 10 OFFSET 30.
- Ten rows returned, all pg_net 0.20.4 in schema extensions.

| Extension | Version | Schema | Member catalog | Member OID | subobject | deptype |
|---|---|---|---|---:|---:|---|
| pg_net | 0.20.4 | extensions | pg_proc | 18615 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_proc | 18616 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18574 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18575 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18579 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18580 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18586 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18587 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18601 | 0 | e |
| pg_net | 0.20.4 | extensions | pg_type | 18602 | 0 | e |

## Query

```sql
select e.extname,e.extversion,n.nspname as extension_schema,
 d.classid::regclass::text as member_catalog,d.objid as member_object_oid,
 d.objsubid as member_subobject_id,d.deptype as dependency_type
from pg_extension e join pg_depend d
 on d.refclassid='pg_extension'::regclass and d.refobjid=e.oid and d.deptype='e'
left join pg_namespace n on n.oid=e.extnamespace
order by e.extname,d.classid::regclass::text,d.objid,d.objsubid
limit 10 offset 30;
```

## Limitations

- This is page 4, not the complete extension member manifest. Continue bounded pages.
- OIDs are database-local; reconcile object identities and extension versions against the protected schema export.
- No production writes, grants, revokes or candidate migrations were executed.
