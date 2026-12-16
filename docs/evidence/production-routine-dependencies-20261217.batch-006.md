# Production routine dependency evidence — batch 006 (routine ordinals 121–140)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 20 routines and 37 dependency edges: schema membership for every routine and language membership for PL/pgSQL routines.
- Exact routine signatures and OIDs retained; dependent and referenced catalog, OIDs, subobject IDs, dependency type and object descriptions are recorded.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 121 | 20941 | `public.social_sponsor_posts()` | sql | pg_proc/20941/0 | pg_namespace/2200/0 | n | schema public |
| 122 | 20913 | `public.social_stats_touch_updated_at()` | plpgsql | pg_proc/20913/0 | pg_language/13619/0 | n | language plpgsql |
| 122 | 20913 | `public.social_stats_touch_updated_at()` | plpgsql | pg_proc/20913/0 | pg_namespace/2200/0 | n | schema public |
| 123 | 21158 | `public.sponsor_enquiry_set_status(_enquiry_id uuid, _status text, _reason text, _sponsor_record_id uuid)` | plpgsql | pg_proc/21158/0 | pg_language/13619/0 | n | language plpgsql |
| 123 | 21158 | `public.sponsor_enquiry_set_status(_enquiry_id uuid, _status text, _reason text, _sponsor_record_id uuid)` | plpgsql | pg_proc/21158/0 | pg_namespace/2200/0 | n | schema public |
| 124 | 19042 | `public.sponsor_eval_approve_risky(_evaluation_id uuid, _approve boolean, _reason text)` | plpgsql | pg_proc/19042/0 | pg_language/13619/0 | n | language plpgsql |
| 124 | 19042 | `public.sponsor_eval_approve_risky(_evaluation_id uuid, _approve boolean, _reason text)` | plpgsql | pg_proc/19042/0 | pg_namespace/2200/0 | n | schema public |
| 125 | 19036 | `public.sponsor_eval_get_workspace()` | plpgsql | pg_proc/19036/0 | pg_language/13619/0 | n | language plpgsql |
| 125 | 19036 | `public.sponsor_eval_get_workspace()` | plpgsql | pg_proc/19036/0 | pg_namespace/2200/0 | n | schema public |
| 126 | 19038 | `public.sponsor_eval_save(_prospect_id uuid, _scores jsonb, _risks jsonb, _decision text, _reason text, _chairman_approval boolean)` | plpgsql | pg_proc/19038/0 | pg_language/13619/0 | n | language plpgsql |
| 126 | 19038 | `public.sponsor_eval_save(_prospect_id uuid, _scores jsonb, _risks jsonb, _decision text, _reason text, _chairman_approval boolean)` | plpgsql | pg_proc/19038/0 | pg_namespace/2200/0 | n | schema public |
| 127 | 19037 | `public.sponsor_eval_save_settings(_weights jsonb, _restricted_categories text[])` | plpgsql | pg_proc/19037/0 | pg_language/13619/0 | n | language plpgsql |
| 127 | 19037 | `public.sponsor_eval_save_settings(_weights jsonb, _restricted_categories text[])` | plpgsql | pg_proc/19037/0 | pg_namespace/2200/0 | n | schema public |
| 128 | 19674 | `public.sponsor_home_attendance_summary()` | plpgsql | pg_proc/19674/0 | pg_language/13619/0 | n | language plpgsql |
| 128 | 19674 | `public.sponsor_home_attendance_summary()` | plpgsql | pg_proc/19674/0 | pg_namespace/2200/0 | n | schema public |
| 129 | 18864 | `public.sponsor_lead_confirm_receipt(_contribution_id uuid, _received_amount_kes numeric, _status text)` | plpgsql | pg_proc/18864/0 | pg_language/13619/0 | n | language plpgsql |
| 129 | 18864 | `public.sponsor_lead_confirm_receipt(_contribution_id uuid, _received_amount_kes numeric, _status text)` | plpgsql | pg_proc/18864/0 | pg_namespace/2200/0 | n | schema public |
| 130 | 18865 | `public.sponsor_lead_create_agreement_upload_url(_agreement_id uuid)` | plpgsql | pg_proc/18865/0 | pg_language/13619/0 | n | language plpgsql |
| 130 | 18865 | `public.sponsor_lead_create_agreement_upload_url(_agreement_id uuid)` | plpgsql | pg_proc/18865/0 | pg_namespace/2200/0 | n | schema public |
| 131 | 19553 | `public.sponsor_lead_get_link_options()` | plpgsql | pg_proc/19553/0 | pg_language/13619/0 | n | language plpgsql |
| 131 | 19553 | `public.sponsor_lead_get_link_options()` | plpgsql | pg_proc/19553/0 | pg_namespace/2200/0 | n | schema public |
| 132 | 19541 | `public.sponsor_lead_get_links()` | plpgsql | pg_proc/19541/0 | pg_language/13619/0 | n | language plpgsql |
| 132 | 19541 | `public.sponsor_lead_get_links()` | plpgsql | pg_proc/19541/0 | pg_namespace/2200/0 | n | schema public |
| 133 | 19554 | `public.sponsor_lead_get_portal_notifications()` | plpgsql | pg_proc/19554/0 | pg_language/13619/0 | n | language plpgsql |
| 133 | 19554 | `public.sponsor_lead_get_portal_notifications()` | plpgsql | pg_proc/19554/0 | pg_namespace/2200/0 | n | schema public |
| 134 | 18859 | `public.sponsor_lead_get_workspace()` | plpgsql | pg_proc/18859/0 | pg_language/13619/0 | n | language plpgsql |
| 134 | 18859 | `public.sponsor_lead_get_workspace()` | plpgsql | pg_proc/18859/0 | pg_namespace/2200/0 | n | schema public |
| 135 | 19549 | `public.sponsor_lead_review_profile_edit(_edit_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/19549/0 | pg_language/13619/0 | n | language plpgsql |
| 135 | 19549 | `public.sponsor_lead_review_profile_edit(_edit_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/19549/0 | pg_namespace/2200/0 | n | schema public |
| 136 | 18860 | `public.sponsor_lead_save_record(_table text, _id uuid, _data jsonb, _reason text)` | plpgsql | pg_proc/18860/0 | pg_language/13619/0 | n | language plpgsql |
| 136 | 18860 | `public.sponsor_lead_save_record(_table text, _id uuid, _data jsonb, _reason text)` | plpgsql | pg_proc/18860/0 | pg_namespace/2200/0 | n | schema public |
| 137 | 19542 | `public.sponsor_lead_set_user_link(_user_id uuid, _sponsor_record_id uuid, _link boolean, _reason text)` | plpgsql | pg_proc/19542/0 | pg_language/13619/0 | n | language plpgsql |
| 137 | 19542 | `public.sponsor_lead_set_user_link(_user_id uuid, _sponsor_record_id uuid, _link boolean, _reason text)` | plpgsql | pg_proc/19542/0 | pg_namespace/2200/0 | n | schema public |
| 138 | 21249 | `public.sponsor_mockup_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/21249/0 | pg_language/13619/0 | n | language plpgsql |
| 138 | 21249 | `public.sponsor_mockup_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/21249/0 | pg_namespace/2200/0 | n | schema public |
| 139 | 19106 | `public.sponsor_packages_seed_starters()` | plpgsql | pg_proc/19106/0 | pg_language/13619/0 | n | language plpgsql |
| 139 | 19106 | `public.sponsor_packages_seed_starters()` | plpgsql | pg_proc/19106/0 | pg_namespace/2200/0 | n | schema public |
| 140 | 21266 | `public.sponsor_page_content_get()` | sql | pg_proc/21266/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All returned edges have dependency type `n` (normal).
- The catalog-tracked edges in this bounded page are schema and language membership only. No relation, other routine, type, or extension edges were returned for these 20 routines in this `pg_depend` slice.
- This does not prove the absence of semantic dependencies in SQL or PL/pgSQL source bodies, nor dependencies assembled through dynamic SQL.
- Continue with ordinals 141–160, then 161–166. Reconcile source definitions and catalog evidence against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
