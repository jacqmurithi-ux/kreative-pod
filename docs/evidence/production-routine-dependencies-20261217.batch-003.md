# Production routine dependency evidence — batch 003 (routine ordinals 61–80)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 20 routines and 34 dependency edges: one schema-membership edge per routine plus language-membership edges for PL/pgSQL routines.
- Retained dependent and referenced catalog names, object OIDs, subobject IDs, dependency type and description.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 61 | 17765 | `public.admin_list_access_requests()` | plpgsql | pg_proc/17765/0 | pg_language/13619/0 | n | language plpgsql |
| 61 | 17765 | `public.admin_list_access_requests()` | plpgsql | pg_proc/17765/0 | pg_namespace/2200/0 | n | schema public |
| 62 | 17766 | `public.admin_set_account_status(_target_user_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/17766/0 | pg_language/13619/0 | n | language plpgsql |
| 62 | 17766 | `public.admin_set_account_status(_target_user_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/17766/0 | pg_namespace/2200/0 | n | schema public |
| 63 | 21361 | `public.blog_can_manage_current_user()` | sql | pg_proc/21361/0 | pg_namespace/2200/0 | n | schema public |
| 64 | 21889 | `public.club_donation_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)` | plpgsql | pg_proc/21889/0 | pg_language/13619/0 | n | language plpgsql |
| 64 | 21889 | `public.club_donation_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)` | plpgsql | pg_proc/21889/0 | pg_namespace/2200/0 | n | schema public |
| 65 | 18100 | `public.club_get_financial_summary()` | plpgsql | pg_proc/18100/0 | pg_language/13619/0 | n | language plpgsql |
| 65 | 18100 | `public.club_get_financial_summary()` | plpgsql | pg_proc/18100/0 | pg_namespace/2200/0 | n | schema public |
| 66 | 17934 | `public.club_get_workspace_bundle()` | plpgsql | pg_proc/17934/0 | pg_language/13619/0 | n | language plpgsql |
| 66 | 17934 | `public.club_get_workspace_bundle()` | plpgsql | pg_proc/17934/0 | pg_namespace/2200/0 | n | schema public |
| 67 | 21097 | `public.club_news_can_manage()` | sql | pg_proc/21097/0 | pg_namespace/2200/0 | n | schema public |
| 68 | 21101 | `public.club_news_delete(_id uuid)` | plpgsql | pg_proc/21101/0 | pg_language/13619/0 | n | language plpgsql |
| 68 | 21101 | `public.club_news_delete(_id uuid)` | plpgsql | pg_proc/21101/0 | pg_namespace/2200/0 | n | schema public |
| 69 | 21099 | `public.club_news_manage_list()` | plpgsql | pg_proc/21099/0 | pg_language/13619/0 | n | language plpgsql |
| 69 | 21099 | `public.club_news_manage_list()` | plpgsql | pg_proc/21099/0 | pg_namespace/2200/0 | n | schema public |
| 70 | 21098 | `public.club_news_public_list()` | sql | pg_proc/21098/0 | pg_namespace/2200/0 | n | schema public |
| 71 | 21107 | `public.club_news_save(_id uuid, _title text, _body text, _publish boolean, _poster_path text, _remove_poster boolean)` | plpgsql | pg_proc/21107/0 | pg_language/13619/0 | n | language plpgsql |
| 71 | 21107 | `public.club_news_save(_id uuid, _title text, _body text, _publish boolean, _poster_path text, _remove_poster boolean)` | plpgsql | pg_proc/21107/0 | pg_namespace/2200/0 | n | schema public |
| 72 | 17935 | `public.club_save_record(_record_id uuid, _record_type text, _data jsonb)` | plpgsql | pg_proc/17935/0 | pg_language/13619/0 | n | language plpgsql |
| 72 | 17935 | `public.club_save_record(_record_id uuid, _record_type text, _data jsonb)` | plpgsql | pg_proc/17935/0 | pg_namespace/2200/0 | n | schema public |
| 73 | 17936 | `public.club_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/17936/0 | pg_language/13619/0 | n | language plpgsql |
| 73 | 17936 | `public.club_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/17936/0 | pg_namespace/2200/0 | n | schema public |
| 74 | 18151 | `public.coach_get_dashboard()` | plpgsql | pg_proc/18151/0 | pg_language/13619/0 | n | language plpgsql |
| 74 | 18151 | `public.coach_get_dashboard()` | plpgsql | pg_proc/18151/0 | pg_namespace/2200/0 | n | schema public |
| 75 | 18152 | `public.coach_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18152/0 | pg_language/13619/0 | n | language plpgsql |
| 75 | 18152 | `public.coach_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18152/0 | pg_namespace/2200/0 | n | schema public |
| 76 | 18153 | `public.coach_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18153/0 | pg_language/13619/0 | n | language plpgsql |
| 76 | 18153 | `public.coach_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18153/0 | pg_namespace/2200/0 | n | schema public |
| 77 | 17764 | `public.get_my_access_status()` | plpgsql | pg_proc/17764/0 | pg_language/13619/0 | n | language plpgsql |
| 77 | 17764 | `public.get_my_access_status()` | plpgsql | pg_proc/17764/0 | pg_namespace/2200/0 | n | schema public |
| 78 | 17937 | `public.get_published_club_content()` | sql | pg_proc/17937/0 | pg_namespace/2200/0 | n | schema public |
| 79 | 19673 | `public.home_attendance_get_report()` | plpgsql | pg_proc/19673/0 | pg_language/13619/0 | n | language plpgsql |
| 79 | 19673 | `public.home_attendance_get_report()` | plpgsql | pg_proc/19673/0 | pg_namespace/2200/0 | n | schema public |
| 80 | 18511 | `public.homepage_hero_can_manage()` | sql | pg_proc/18511/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All edges returned have dependency type `n` (normal).
- This page records schema and procedural-language dependencies only. No relation, other routine, type, or extension dependency edges were returned for these 20 routines in this `pg_depend` slice.
- This absence is not proof of no semantic references. SQL/PLpgSQL bodies and dynamic SQL may contain references that PostgreSQL does not track in `pg_depend`.
- Continue with ordinals 81–100. Reconcile source definitions and the protected PostgreSQL 17.11 schema-only export separately.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
