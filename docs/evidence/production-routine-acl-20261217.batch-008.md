# Production routine ACL evidence — batch 008 (ordinals 141–160)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default marker, expanded grantor/grantee/privilege/grantability, schema USAGE and effective EXECUTE.
- Owner `postgres` for all rows; all explicit entries are non-grantable and granted by postgres; postgres effective EXECUTE is true for all rows.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 141 | `public.sponsor_page_content_save(jsonb)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 142 | `public.sponsor_portal_get()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 143 | `public.sponsor_portal_save_details(text,text,text,text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 144 | `public.sponsor_portal_submit_request(text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 145 | `public.sponsor_proposal_save(uuid,uuid,uuid,uuid,text,text,numeric,text,date,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 146 | `public.sponsor_proposal_set_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 147 | `public.sponsor_public_settings_save(uuid,boolean,boolean,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 148 | `public.sponsor_template_save(text,text,jsonb)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 149 | `public.sponsor_template_update(uuid,text,text,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 150 | `public.submit_sponsor_enquiry(text,text,text,text,text[],text,boolean,text,bigint)` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |
| 151 | `public.tm_get_audit(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 152 | `public.tm_get_expenses()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 153 | `public.tm_review_expense(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 154 | `public.tm_save_record(uuid,text,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 155 | `public.tm_set_publication_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 156 | `public.tm_submit_expense(uuid,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 157 | `public.treasurer_confirm_opening_balance(numeric,text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 158 | `public.treasurer_create_adjustment(uuid,numeric,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 159 | `public.treasurer_get_dashboard()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 160 | `public.treasurer_get_period_summary(date,date)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role throughout this page.

## Notes and limits

- `X` denotes EXECUTE.
- Ordinal 150 is the only routine in this page granting anon EXECUTE directly.
- Effective privilege includes role membership/inheritance and is separate from direct ACL entries.
- This page is a bounded current-object ACL capture, not the final per-owner default ACL reconciliation.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
