# Production routine ACL evidence — batch 007 (ordinals 121–140)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default marker, expanded grantor/grantee/privilege/grantability, schema USAGE and effective EXECUTE.
- Owner `postgres` for all rows; all explicit ACL entries are non-grantable and granted by postgres; postgres effective EXECUTE is true for all rows.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 121 | `public.social_sponsor_posts()` | `{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}` | No | Yes | Yes |
| 122 | `public.social_stats_touch_updated_at()` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 123 | `public.sponsor_enquiry_set_status(uuid,text,text,uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 124 | `public.sponsor_eval_approve_risky(uuid,boolean,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 125 | `public.sponsor_eval_get_workspace()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 126 | `public.sponsor_eval_save(uuid,jsonb,jsonb,text,text,boolean)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 127 | `public.sponsor_eval_save_settings(jsonb,text[])` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 128 | `public.sponsor_home_attendance_summary()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 129 | `public.sponsor_lead_confirm_receipt(uuid,numeric,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 130 | `public.sponsor_lead_create_agreement_upload_url(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 131 | `public.sponsor_lead_get_link_options()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 132 | `public.sponsor_lead_get_links()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 133 | `public.sponsor_lead_get_portal_notifications()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 134 | `public.sponsor_lead_get_workspace()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 135 | `public.sponsor_lead_review_profile_edit(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 136 | `public.sponsor_lead_save_record(text,uuid,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 137 | `public.sponsor_lead_set_user_link(uuid,uuid,boolean,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 138 | `public.sponsor_mockup_set_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 139 | `public.sponsor_packages_seed_starters()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 140 | `public.sponsor_page_content_get()` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role across this page.

## Notes and limits

- `X` denotes EXECUTE.
- Ordinal 122 is service_role-only among API roles; ordinal 140 explicitly grants anon EXECUTE. No other routine in this page grants anon.
- Effective privilege includes role membership/inheritance and is distinct from direct ACL entries.
- This is a bounded page only. Role-membership closure, per-owner default ACL reconciliation, protected schema dump comparison and complete ACL reconciliation remain open.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
