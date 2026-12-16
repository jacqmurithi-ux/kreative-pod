# Production routine ACL evidence — batch 004 (ordinals 61–80)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query ordered by schema, routine name, identity arguments, OID.
- Raw ACL, NULL/default status, expanded ACL grantor/grantee/privilege/grantability, schema USAGE and effective EXECUTE captured.
- Owner is `postgres` for every row; expanded entries are non-grantable and granted by postgres; postgres effective EXECUTE is true throughout.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 61 | `public.admin_list_access_requests()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 62 | `public.admin_set_account_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 63 | `public.blog_can_manage_current_user()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 64 | `public.club_donation_finalize_payment(text,bigint,text,jsonb)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 65 | `public.club_get_financial_summary()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 66 | `public.club_get_workspace_bundle()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 67 | `public.club_news_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 68 | `public.club_news_delete(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 69 | `public.club_news_manage_list()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 70 | `public.club_news_public_list()` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |
| 71 | `public.club_news_save(uuid,text,text,boolean,text,boolean)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 72 | `public.club_save_record(uuid,text,jsonb)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 73 | `public.club_set_publication_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 74 | `public.coach_get_dashboard()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 75 | `public.coach_save_record(uuid,text,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 76 | `public.coach_set_publication_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 77 | `public.get_my_access_status()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 78 | `public.get_published_club_content()` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |
| 79 | `public.home_attendance_get_report()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 80 | `public.homepage_hero_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role across this page.

## Notes and limits

- `X` denotes EXECUTE.
- Only ordinals 70 and 78 grant anon direct EXECUTE in this page.
- Effective privilege is reported separately from raw ACL and includes inherited role membership.
- This bounded page does not complete full ACL/default ACL reconciliation or role membership closure.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
