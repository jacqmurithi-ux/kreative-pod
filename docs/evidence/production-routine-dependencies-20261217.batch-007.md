# Production routine dependency evidence — batch 007 (routine ordinals 141–160)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 20 routines and 39 dependency edges: schema membership for every routine plus language membership for PL/pgSQL routines.
- Exact identity-qualified names, routine OIDs, dependent/referenced catalogs and OIDs, subobject IDs, dependency types and descriptions are retained.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 141 | 21267 | `public.sponsor_page_content_save(_content jsonb)` | plpgsql | pg_proc/21267/0 | pg_language/13619/0 | n | language plpgsql |
| 141 | 21267 | `public.sponsor_page_content_save(_content jsonb)` | plpgsql | pg_proc/21267/0 | pg_namespace/2200/0 | n | schema public |
| 142 | 19543 | `public.sponsor_portal_get()` | plpgsql | pg_proc/19543/0 | pg_language/13619/0 | n | language plpgsql |
| 142 | 19543 | `public.sponsor_portal_get()` | plpgsql | pg_proc/19543/0 | pg_namespace/2200/0 | n | schema public |
| 143 | 19548 | `public.sponsor_portal_save_details(_company_name text, _contact_person text, _contact_email text, _contact_phone text, _logo_url text, _public_description text)` | plpgsql | pg_proc/19548/0 | pg_language/13619/0 | n | language plpgsql |
| 143 | 19548 | `public.sponsor_portal_save_details(_company_name text, _contact_person text, _contact_email text, _contact_phone text, _logo_url text, _public_description text)` | plpgsql | pg_proc/19548/0 | pg_namespace/2200/0 | n | schema public |
| 144 | 19547 | `public.sponsor_portal_submit_request(_type text, _title text, _details text)` | plpgsql | pg_proc/19547/0 | pg_language/13619/0 | n | language plpgsql |
| 144 | 19547 | `public.sponsor_portal_submit_request(_type text, _title text, _details text)` | plpgsql | pg_proc/19547/0 | pg_namespace/2200/0 | n | schema public |
| 145 | 19045 | `public.sponsor_proposal_save(_id uuid, _prospect_id uuid, _package_id uuid, _template_id uuid, _title text, _content_html text, _amount_kes numeric, _duration text, _follow_up_date date, _reason text)` | plpgsql | pg_proc/19045/0 | pg_language/13619/0 | n | language plpgsql |
| 145 | 19045 | `public.sponsor_proposal_save(_id uuid, _prospect_id uuid, _package_id uuid, _template_id uuid, _title text, _content_html text, _amount_kes numeric, _duration text, _follow_up_date date, _reason text)` | plpgsql | pg_proc/19045/0 | pg_namespace/2200/0 | n | schema public |
| 146 | 19046 | `public.sponsor_proposal_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/19046/0 | pg_language/13619/0 | n | language plpgsql |
| 146 | 19046 | `public.sponsor_proposal_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/19046/0 | pg_namespace/2200/0 | n | schema public |
| 147 | 21185 | `public.sponsor_public_settings_save(_record_id uuid, _show_on_public_wall boolean, _fan_offer_enabled boolean, _fan_offer_text text, _public_description text)` | plpgsql | pg_proc/21185/0 | pg_language/13619/0 | n | language plpgsql |
| 147 | 21185 | `public.sponsor_public_settings_save(_record_id uuid, _show_on_public_wall boolean, _fan_offer_enabled boolean, _fan_offer_text text, _public_description text)` | plpgsql | pg_proc/21185/0 | pg_namespace/2200/0 | n | schema public |
| 148 | 19043 | `public.sponsor_template_save(_name text, _kind text, _sections jsonb)` | plpgsql | pg_proc/19043/0 | pg_language/13619/0 | n | language plpgsql |
| 148 | 19043 | `public.sponsor_template_save(_name text, _kind text, _sections jsonb)` | plpgsql | pg_proc/19043/0 | pg_namespace/2200/0 | n | schema public |
| 149 | 19044 | `public.sponsor_template_update(_id uuid, _name text, _kind text, _sections jsonb, _reason text)` | plpgsql | pg_proc/19044/0 | pg_language/13619/0 | n | language plpgsql |
| 149 | 19044 | `public.sponsor_template_update(_id uuid, _name text, _kind text, _sections jsonb, _reason text)` | plpgsql | pg_proc/19044/0 | pg_namespace/2200/0 | n | schema public |
| 150 | 21159 | `public.submit_sponsor_enquiry(p_name text, p_email text, p_business text, p_phone text, p_interests text[], p_message text, p_news_opt_in boolean, p_website_confirm text, p_form_started_ms bigint)` | plpgsql | pg_proc/21159/0 | pg_language/13619/0 | n | language plpgsql |
| 150 | 21159 | `public.submit_sponsor_enquiry(p_name text, p_email text, p_business text, p_phone text, p_interests text[], p_message text, p_news_opt_in boolean, p_website_confirm text, p_form_started_ms bigint)` | plpgsql | pg_proc/21159/0 | pg_namespace/2200/0 | n | schema public |
| 151 | 18003 | `public.tm_get_audit(_record_id uuid)` | plpgsql | pg_proc/18003/0 | pg_language/13619/0 | n | language plpgsql |
| 151 | 18003 | `public.tm_get_audit(_record_id uuid)` | plpgsql | pg_proc/18003/0 | pg_namespace/2200/0 | n | schema public |
| 152 | 18094 | `public.tm_get_expenses()` | plpgsql | pg_proc/18094/0 | pg_language/13619/0 | n | language plpgsql |
| 152 | 18094 | `public.tm_get_expenses()` | plpgsql | pg_proc/18094/0 | pg_namespace/2200/0 | n | schema public |
| 153 | 18099 | `public.tm_review_expense(_expense_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/18099/0 | pg_language/13619/0 | n | language plpgsql |
| 153 | 18099 | `public.tm_review_expense(_expense_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/18099/0 | pg_language/13619/0 | n | language plpgsql |
| 153 | 18099 | `public.tm_review_expense(_expense_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/18099/0 | pg_namespace/2200/0 | n | schema public |
| 154 | 18001 | `public.tm_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18001/0 | pg_language/13619/0 | n | language plpgsql |
| 154 | 18001 | `public.tm_save_record(_record_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18001/0 | pg_namespace/2200/0 | n | schema public |
| 155 | 18002 | `public.tm_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18002/0 | pg_language/13619/0 | n | language plpgsql |
| 155 | 18002 | `public.tm_set_publication_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18002/0 | pg_namespace/2200/0 | n | schema public |
| 156 | 18095 | `public.tm_submit_expense(_expense_id uuid, _data jsonb, _reason text)` | plpgsql | pg_proc/18095/0 | pg_language/13619/0 | n | language plpgsql |
| 156 | 18095 | `public.tm_submit_expense(_expense_id uuid, _data jsonb, _reason text)` | plpgsql | pg_proc/18095/0 | pg_namespace/2200/0 | n | schema public |
| 157 | 18271 | `public.treasurer_confirm_opening_balance(_amount_kes numeric, _note text, _confirm_as text, _reason text)` | plpgsql | pg_proc/18271/0 | pg_language/13619/0 | n | language plpgsql |
| 157 | 18271 | `public.treasurer_confirm_opening_balance(_amount_kes numeric, _note text, _confirm_as text, _reason text)` | plpgsql | pg_proc/18271/0 | pg_namespace/2200/0 | n | schema public |
| 158 | 18282 | `public.treasurer_create_adjustment(_record_id uuid, _amount_kes numeric, _reason text)` | plpgsql | pg_proc/18282/0 | pg_language/13619/0 | n | language plpgsql |
| 158 | 18282 | `public.treasurer_create_adjustment(_record_id uuid, _amount_kes numeric, _reason text)` | plpgsql | pg_proc/18282/0 | pg_namespace/2200/0 | n | schema public |
| 159 | 18264 | `public.treasurer_get_dashboard()` | plpgsql | pg_proc/18264/0 | pg_language/13619/0 | n | language plpgsql |
| 159 | 18264 | `public.treasurer_get_dashboard()` | plpgsql | pg_proc/18264/0 | pg_namespace/2200/0 | n | schema public |
| 160 | 18281 | `public.treasurer_get_period_summary(_start_date date, _end_date date)` | plpgsql | pg_proc/18281/0 | pg_language/13619/0 | n | language plpgsql |
| 160 | 18281 | `public.treasurer_get_period_summary(_start_date date, _end_date date)` | plpgsql | pg_proc/18281/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All returned edges have dependency type `n` (normal).
- The catalog-tracked edges in this bounded page are schema and language membership only; no relation, other routine, type, or extension dependencies were returned in this `pg_depend` slice.
- Absence of catalog edges is not proof of no semantic dependency. Function source definitions, dynamic SQL and runtime-resolved names need separate analysis.
- Continue with ordinals 161–166. Reconcile the complete routine catalog pages against source definitions and the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
