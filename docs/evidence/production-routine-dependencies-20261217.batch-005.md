# Production routine dependency evidence — batch 005 (routine ordinals 101–120)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 20 routines and 34 dependency edges: schema membership for each routine plus language membership for PL/pgSQL routines.
- Each edge retains dependent/referenced catalog names, OIDs, subobject IDs, dependency type and description.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 101 | 18459 | `public.media_set_fan_photo_status(_record_id uuid, _approved boolean, _consent_confirmed boolean, _identifiable_children boolean, _child_consent_confirmed boolean, _reason text)` | plpgsql | pg_proc/18459/0 | pg_language/13619/0 | n | language plpgsql |
| 101 | 18459 | `public.media_set_fan_photo_status(_record_id uuid, _approved boolean, _consent_confirmed boolean, _identifiable_children boolean, _child_consent_confirmed boolean, _reason text)` | plpgsql | pg_proc/18459/0 | pg_namespace/2200/0 | n | schema public |
| 102 | 18456 | `public.media_set_social_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18456/0 | pg_language/13619/0 | n | language plpgsql |
| 102 | 18456 | `public.media_set_social_status(_record_id uuid, _new_status text, _reason text)` | plpgsql | pg_proc/18456/0 | pg_namespace/2200/0 | n | schema public |
| 103 | 19550 | `public.media_set_sponsor_shares(_table text, _record_id uuid, _sponsor_record_ids uuid[], _reason text)` | plpgsql | pg_proc/19550/0 | pg_language/13619/0 | n | language plpgsql |
| 103 | 19550 | `public.media_set_sponsor_shares(_table text, _record_id uuid, _sponsor_record_ids uuid[], _reason text)` | plpgsql | pg_proc/19550/0 | pg_namespace/2200/0 | n | schema public |
| 104 | 21122 | `public.record_event(_event_type text, _visitor_id uuid, _source text)` | plpgsql | pg_proc/21122/0 | pg_language/13619/0 | n | language plpgsql |
| 104 | 21122 | `public.record_event(_event_type text, _visitor_id uuid, _source text)` | plpgsql | pg_proc/21122/0 | pg_namespace/2200/0 | n | schema public |
| 105 | 18323 | `public.secretary_find_player_duplicates(_name text, _date_of_birth date, _fkf_number text)` | plpgsql | pg_proc/18323/0 | pg_language/13619/0 | n | language plpgsql |
| 105 | 18323 | `public.secretary_find_player_duplicates(_name text, _date_of_birth date, _fkf_number text)` | plpgsql | pg_proc/18323/0 | pg_namespace/2200/0 | n | schema public |
| 106 | 18319 | `public.secretary_get_workspace()` | plpgsql | pg_proc/18319/0 | pg_language/13619/0 | n | language plpgsql |
| 106 | 18319 | `public.secretary_get_workspace()` | plpgsql | pg_proc/18319/0 | pg_namespace/2200/0 | n | schema public |
| 107 | 18329 | `public.secretary_log_duplicate_decision(_record_id uuid, _match_id uuid, _resolution text, _reason text)` | plpgsql | pg_proc/18329/0 | pg_language/13619/0 | n | language plpgsql |
| 107 | 18329 | `public.secretary_log_duplicate_decision(_record_id uuid, _match_id uuid, _resolution text, _reason text)` | plpgsql | pg_proc/18329/0 | pg_namespace/2200/0 | n | schema public |
| 108 | 18324 | `public.secretary_merge_player_records(_keep_id uuid, _duplicate_id uuid, _reason text)` | plpgsql | pg_proc/18324/0 | pg_language/13619/0 | n | language plpgsql |
| 108 | 18324 | `public.secretary_merge_player_records(_keep_id uuid, _duplicate_id uuid, _reason text)` | plpgsql | pg_proc/18324/0 | pg_namespace/2200/0 | n | schema public |
| 109 | 18320 | `public.secretary_save_record(_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18320/0 | pg_language/13619/0 | n | language plpgsql |
| 109 | 18320 | `public.secretary_save_record(_id uuid, _section_key text, _data jsonb, _reason text)` | plpgsql | pg_proc/18320/0 | pg_namespace/2200/0 | n | schema public |
| 110 | 18321 | `public.secretary_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/18321/0 | pg_language/13619/0 | n | language plpgsql |
| 110 | 18321 | `public.secretary_set_status(_id uuid, _status text, _reason text)` | plpgsql | pg_proc/18321/0 | pg_namespace/2200/0 | n | schema public |
| 111 | 21972 | `public.shop_add_business_days(_start date, _days integer)` | plpgsql | pg_proc/21972/0 | pg_language/13619/0 | n | language plpgsql |
| 111 | 21972 | `public.shop_add_business_days(_start date, _days integer)` | plpgsql | pg_proc/21972/0 | pg_namespace/2200/0 | n | schema public |
| 112 | 21849 | `public.shop_adjust_stock(_product_id uuid, _quantity_change integer, _reason text)` | sql | pg_proc/21849/0 | pg_namespace/2200/0 | n | schema public |
| 113 | 21859 | `public.shop_checkout_rate_limit(_ip_hash text)` | sql | pg_proc/21859/0 | pg_namespace/2200/0 | n | schema public |
| 114 | 21781 | `public.shop_create_order(_items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text)` | plpgsql | pg_proc/21781/0 | pg_language/13619/0 | n | language plpgsql |
| 114 | 21781 | `public.shop_create_order(_items jsonb, _customer_name text, _customer_email text, _customer_phone text, _fulfillment text, _delivery_details text)` | plpgsql | pg_proc/21781/0 | pg_namespace/2200/0 | n | schema public |
| 115 | 21780 | `public.shop_expire_orders()` | plpgsql | pg_proc/21780/0 | pg_language/13619/0 | n | language plpgsql |
| 115 | 21780 | `public.shop_expire_orders()` | plpgsql | pg_proc/21780/0 | pg_namespace/2200/0 | n | schema public |
| 116 | 21782 | `public.shop_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)` | plpgsql | pg_proc/21782/0 | pg_language/13619/0 | n | language plpgsql |
| 116 | 21782 | `public.shop_finalize_payment(_reference text, _amount_minor bigint, _currency text, _provider_payload jsonb)` | plpgsql | pg_proc/21782/0 | pg_namespace/2200/0 | n | schema public |
| 117 | 21761 | `public.shop_manager_access()` | sql | pg_proc/21761/0 | pg_namespace/2200/0 | n | schema public |
| 118 | 21853 | `public.shop_mark_fulfilled(_order_id uuid)` | sql | pg_proc/21853/0 | pg_namespace/2200/0 | n | schema public |
| 119 | 21963 | `public.shop_update_fulfillment(_order_id uuid, _new_status text, _note text)` | plpgsql | pg_proc/21963/0 | pg_language/13619/0 | n | language plpgsql |
| 119 | 21963 | `public.shop_update_fulfillment(_order_id uuid, _new_status text, _note text)` | plpgsql | pg_proc/21963/0 | pg_namespace/2200/0 | n | schema public |
| 120 | 20942 | `public.social_monthly_summary()` | sql | pg_proc/20942/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All returned edges have dependency type `n` (normal).
- The catalog-tracked edges in this page are schema and language membership only; no relation, other routine, type, or extension dependencies were returned in this slice.
- Absence of a `pg_depend` edge is not proof of no semantic dependency. SQL/PLpgSQL source bodies and dynamic SQL need separate analysis.
- Continue with ordinals 121–140; reconcile all source definitions and this catalog evidence against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
