# Extension-owned pg_type inventory — batch 39

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Source: `pg_depend` extension ownership edges (`deptype='e'`) joined to `pg_type`.
- All returned object OIDs, schemas, names, type kinds/categories and extension versions are retained below.

## Query

```sql
SELECT e.extname, e.extversion, d.objid AS object_oid,
       t.typnamespace::regnamespace::text AS object_schema,
       t.typname, t.typtype, t.typcategory,
       pg_describe_object(d.classid,d.objid,d.objsubid) AS owned_object
FROM pg_depend d
JOIN pg_extension e ON d.refclassid='pg_extension'::regclass AND d.refobjid=e.oid
JOIN pg_type t ON d.classid='pg_type'::regclass AND d.objid=t.oid
WHERE d.deptype='e'
ORDER BY e.extname, t.typnamespace::regnamespace::text, t.typname;
```

## Results (24 rows)

| Extension | Version | OID | Schema | Type name | Kind | Category | Described object |
|---|---:|---:|---|---|:---:|:---:|---|
| pg_cron | 1.6.4 | 18525 | cron | _job | b | A | type cron.job[] |
| pg_cron | 1.6.4 | 18544 | cron | _job_run_details | b | A | type cron.job_run_details[] |
| pg_cron | 1.6.4 | 18526 | cron | job | c | C | type cron.job |
| pg_cron | 1.6.4 | 18545 | cron | job_run_details | c | C | type cron.job_run_details |
| pg_net | 0.20.4 | 18586 | net | __http_response | b | A | type net._http_response[] |
| pg_net | 0.20.4 | 18574 | net | _http_method | b | A | type net.http_method[] |
| pg_net | 0.20.4 | 18579 | net | _http_request_queue | b | A | type net.http_request_queue[] |
| pg_net | 0.20.4 | 18587 | net | _http_response | c | C | type net._http_response |
| pg_net | 0.20.4 | 18610 | net | _http_response_1 | b | A | type net.http_response[] |
| pg_net | 0.20.4 | 18613 | net | _http_response_result | b | A | type net.http_response_result[] |
| pg_net | 0.20.4 | 18601 | net | _request_status | b | A | type net.request_status[] |
| pg_net | 0.20.4 | 18575 | net | http_method | d | S | type net.http_method |
| pg_net | 0.20.4 | 18580 | net | http_request_queue | c | C | type net.http_request_queue |
| pg_net | 0.20.4 | 18611 | net | http_response | c | C | type net.http_response |
| pg_net | 0.20.4 | 18614 | net | http_response_result | c | C | type net.http_response_result |
| pg_net | 0.20.4 | 18602 | net | request_status | e | E | type net.request_status |
| pg_stat_statements | 1.11 | 16421 | extensions | _pg_stat_statements | b | A | type pg_stat_statements[] |
| pg_stat_statements | 1.11 | 16404 | extensions | _pg_stat_statements_info | b | A | type pg_stat_statements_info[] |
| pg_stat_statements | 1.11 | 16422 | extensions | pg_stat_statements | c | C | type pg_stat_statements |
| pg_stat_statements | 1.11 | 16405 | extensions | pg_stat_statements_info | c | C | type pg_stat_statements_info |
| supabase_vault | 0.3.1 | 16622 | vault | _decrypted_secrets | b | A | type vault.decrypted_secrets[] |
| supabase_vault | 0.3.1 | 16609 | vault | _secrets | b | A | type vault.secrets[] |
| supabase_vault | 0.3.1 | 16623 | vault | decrypted_secrets | c | C | type vault.decrypted_secrets |
| supabase_vault | 0.3.1 | 16610 | vault | secrets | c | C | type vault.secrets |

## Count reconciliation

The grouped count query returned 24 extension-owned `pg_type` records:
- pg_cron 4
- pg_net 12
- pg_stat_statements 4
- supabase_vault 4

The object-level inventory contains 24 rows and reconciles to those counts. Extension-owned `pg_proc` inventory remains separately counted at 76 objects across seven extensions; `pg_class` inventory is 11 objects across four extensions. This is ownership inventory only, not full extension DDL or all dependency closure.

No production writes.
