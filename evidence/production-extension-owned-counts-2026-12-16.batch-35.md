# Extension-owned object inventory — batch 35

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- Server: PostgreSQL 17.11
- Method: read-only catalogue query joining `pg_depend` to `pg_extension`, scoped to extension ownership dependency type `e`.
- No production writes.

## Exact query

```sql
SELECT e.extname, e.extversion, e.extnamespace::regnamespace::text AS extension_schema,
       d.classid::regclass::text AS catalog_class, d.deptype, count(*) AS owned_object_count
FROM pg_depend d
JOIN pg_extension e
  ON d.refclassid = 'pg_extension'::regclass
 AND d.refobjid = e.oid
WHERE d.deptype = 'e'
GROUP BY e.extname, e.extversion, e.extnamespace, d.classid, d.deptype
ORDER BY e.extname, catalog_class, d.deptype;
```

## Returned grouped counts

| Extension | Version | Extension schema | Catalogue class | Dependency type | Count |
|---|---:|---|---|:---:|---:|
| pg_cron | 1.6.4 | pg_catalog | pg_class | e | 4 |
| pg_cron | 1.6.4 | pg_catalog | pg_namespace | e | 1 |
| pg_cron | 1.6.4 | pg_catalog | pg_proc | e | 7 |
| pg_cron | 1.6.4 | pg_catalog | pg_type | e | 4 |
| pg_net | 0.20.4 | extensions | pg_class | e | 3 |
| pg_net | 0.20.4 | extensions | pg_namespace | e | 1 |
| pg_net | 0.20.4 | extensions | pg_proc | e | 12 |
| pg_net | 0.20.4 | extensions | pg_type | e | 12 |
| pg_stat_statements | 1.11 | extensions | pg_class | e | 2 |
| pg_stat_statements | 1.11 | extensions | pg_proc | e | 3 |
| pg_stat_statements | 1.11 | extensions | pg_type | e | 4 |
| pgcrypto | 1.3 | extensions | pg_proc | e | 36 |
| plpgsql | 1.0 | pg_catalog | pg_language | e | 1 |
| plpgsql | 1.0 | pg_catalog | pg_proc | e | 3 |
| supabase_vault | 0.3.1 | vault | pg_class | e | 2 |
| supabase_vault | 0.3.1 | vault | pg_proc | e | 5 |
| supabase_vault | 0.3.1 | vault | pg_type | e | 4 |
| uuid-ossp | 1.1 | extensions | pg_proc | e | 10 |

## Important capture limitation

A preceding detailed object-name query used `LIMIT 100`, so its output is not a complete extension-owned object manifest. This batch records the unbounded grouped counts above only. It does not claim complete object-level definitions or dependency closure. The next capture must retrieve exact objects in bounded per-extension/per-catalogue-class batches, with counts reconciled to these grouped totals.

The extension list and versions here reflect the extension-owned dependencies returned by the catalogue query. They are not a complete PostgreSQL schema export.
