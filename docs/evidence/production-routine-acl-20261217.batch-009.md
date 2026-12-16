# Production routine ACL evidence — batch 009 (ordinals 161–166)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default marker, expanded grantor/grantee/privilege/grantability, schema USAGE and effective EXECUTE.
- Owner `postgres` for all rows; all explicit entries are non-grantable and granted by postgres; postgres effective EXECUTE is true for all rows.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 161 | `public.treasurer_public_published_reports()` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |
| 162 | `public.treasurer_receipt_access(text,boolean)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 163 | `public.treasurer_review_record(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 164 | `public.treasurer_review_tm_transport(uuid,text,text,numeric)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 165 | `public.treasurer_save_record(uuid,text,text,numeric,date,text,text,text,jsonb,uuid,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 166 | `public.treasurer_submit_requisition(text,numeric,text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role throughout this page.

## Notes and limits

- `X` denotes EXECUTE.
- Ordinal 161 is the only routine in this page granting anon EXECUTE directly.
- Effective privilege includes role membership/inheritance and is distinct from direct ACL entries.
- This is the final bounded current-object ACL page. The complete 166-routine ACL inventory is now represented by pages 001–009, but role-membership paths, default ACL creation-time semantics and protected schema-dump comparison remain separate reconciliation gates.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
