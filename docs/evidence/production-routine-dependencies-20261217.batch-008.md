# Production routine dependency evidence — batch 008 (routine ordinals 161–166)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 6 routines and 11 dependency edges: one schema-membership edge per routine plus language membership for each PL/pgSQL routine.
- Exact routine signatures and OIDs, dependent/referenced catalog names and OIDs, subobject IDs, dependency types and descriptions retained.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 161 | 18278 | `public.treasurer_public_published_reports()` | sql | pg_proc/18278/0 | pg_namespace/2200/0 | n | schema public |
| 162 | 18272 | `public.treasurer_receipt_access(_owner text, _upload boolean)` | plpgsql | pg_proc/18272/0 | pg_language/13619/0 | n | language plpgsql |
| 162 | 18272 | `public.treasurer_receipt_access(_owner text, _upload boolean)` | plpgsql | pg_proc/18272/0 | pg_namespace/2200/0 | n | schema public |
| 163 | 18270 | `public.treasurer_review_record(_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/18270/0 | pg_language/13619/0 | n | language plpgsql |
| 163 | 18270 | `public.treasurer_review_record(_id uuid, _decision text, _reason text)` | plpgsql | pg_proc/18270/0 | pg_namespace/2200/0 | n | schema public |
| 164 | 18279 | `public.treasurer_review_tm_transport(_id uuid, _decision text, _reason text, _approved_amount_kes numeric)` | plpgsql | pg_proc/18279/0 | pg_language/13619/0 | n | language plpgsql |
| 164 | 18279 | `public.treasurer_review_tm_transport(_id uuid, _decision text, _reason text, _approved_amount_kes numeric)` | plpgsql | pg_proc/18279/0 | pg_namespace/2200/0 | n | schema public |
| 165 | 18265 | `public.treasurer_save_record(_id uuid, _record_type text, _title text, _amount_kes numeric, _record_date date, _category text, _source text, _receipt_reference text, _payload jsonb, _sponsor_user_id uuid, _reason text)` | plpgsql | pg_proc/18265/0 | pg_language/13619/0 | n | language plpgsql |
| 165 | 18265 | `public.treasurer_save_record(_id uuid, _record_type text, _title text, _amount_kes numeric, _record_date date, _category text, _source text, _receipt_reference text, _payload jsonb, _sponsor_user_id uuid, _reason text)` | plpgsql | pg_proc/18265/0 | pg_namespace/2200/0 | n | schema public |
| 166 | 18269 | `public.treasurer_submit_requisition(_title text, _amount_kes numeric, _category text, _purpose text, _receipt_reference text)` | plpgsql | pg_proc/18269/0 | pg_language/13619/0 | n | language plpgsql |
| 166 | 18269 | `public.treasurer_submit_requisition(_title text, _amount_kes numeric, _category text, _purpose text, _receipt_reference text)` | plpgsql | pg_proc/18269/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All returned edges have dependency type `n` (normal).
- The catalog-tracked dependencies in this bounded final page are schema and language membership only. No relation, other routine, type, or extension edges were returned for these six routines in this `pg_depend` slice.
- Absence of a catalog edge is not proof of no semantic dependency. SQL/PLpgSQL source bodies, dynamic SQL and runtime-resolved names need separate analysis.
- This completes the bounded `pg_depend` routine-object extraction across all 166 routines. It is not a complete semantic dependency manifest or full database-wide dependency export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
