# Extension-owned pg_class objects — batch 38

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Query: extension dependency type `e`, dependent catalogue class `pg_class`.
- Returned 11 objects across four extensions. Object OIDs retained as observed in this database.

## Query

```sql
SELECT e.extname, e.extversion, d.classid::regclass::text AS catalog_class,
       d.objid, d.objsubid,
       pg_describe_object(d.classid,d.objid,d.objsubid) AS owned_object
FROM pg_depend d
JOIN pg_extension e ON d.refclassid='pg_extension'::regclass AND d.refobjid=e.oid
WHERE d.deptype='e' AND d.classid='pg_class'::regclass
ORDER BY e.extname, owned_object;
```

## Results

| Extension | Version | Object OID | Owned object |
|---|---:|---:|---|
| pg_cron | 1.6.4 | 18523 | sequence cron.jobid_seq |
| pg_cron | 1.6.4 | 18542 | sequence cron.runid_seq |
| pg_cron | 1.6.4 | 18524 | table cron.job |
| pg_cron | 1.6.4 | 18543 | table cron.job_run_details |
| pg_net | 0.20.4 | 18577 | sequence net.http_request_queue_id_seq |
| pg_net | 0.20.4 | 18585 | table net._http_response |
| pg_net | 0.20.4 | 18578 | table net.http_request_queue |
| pg_stat_statements | 1.11 | 16420 | view pg_stat_statements |
| pg_stat_statements | 1.11 | 16403 | view pg_stat_statements_info |
| supabase_vault | 0.3.1 | 16608 | table vault.secrets |
| supabase_vault | 0.3.1 | 16621 | view vault.decrypted_secrets |

## Reconciliation note

The prior grouped extension-owned count query reported pg_class totals:
- pg_cron: 4
- pg_net: 3
- pg_stat_statements: 2
- supabase_vault: 2

This object-level result reconciles exactly to those grouped counts (11 objects total). Other extension-owned catalogue classes (notably pg_proc and pg_type) remain to be captured in bounded batches. No production writes.
