# KREATIVE POD production public-function evidence — batch 14J

Captured 2026-12-16 from PostgreSQL 17.11, read-only.
Scope: public functions ordered by name/OID, LIMIT 8 OFFSET 96. Exactly 8 rows returned.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' order by p.proname,p.oid limit 8 offset 96;
```

## Captured identities and attributes

All owners postgres; non-leakproof, non-strict, parallel unsafe; `search_path=""`; all raw ACLs `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`, except `treasurer_public_published_reports`, which additionally grants EXECUTE to anon.

| OID | Function | Identity arguments | Security | Volatility |
|---:|---|---|---|---|
| 18002 | tm_set_publication_status | _record_id uuid, _new_status text, _reason text | DEFINER | VOLATILE |
| 18095 | tm_submit_expense | _expense_id uuid, _data jsonb, _reason text | DEFINER | VOLATILE |
| 18271 | treasurer_confirm_opening_balance | _amount_kes numeric, _note text, _confirm_as text, _reason text | DEFINER | VOLATILE |
| 18282 | treasurer_create_adjustment | _record_id uuid, _amount_kes numeric, _reason text | DEFINER | VOLATILE |
| 18264 | treasurer_get_dashboard | none | DEFINER | STABLE |
| 18281 | treasurer_get_period_summary | _start_date date, _end_date date | DEFINER | STABLE |
| 18278 | treasurer_public_published_reports | none | DEFINER | STABLE |
| 18272 | treasurer_receipt_access | _owner text, _upload boolean | DEFINER | STABLE |

## Definition retention
The live query returned full `pg_get_functiondef` text for all eight records. This note retains the query and metadata, not all function bodies. It is not a reconstructable source export; an authorized raw machine-readable export remains required.

## Pagination count
Independent catalogue count returned 108 public functions and 58 private functions. OFFSET 96 returned 8 public functions. This completes the 108-row public-function pagination (0–107) at the count observed in this session. Earlier eight-row batches cover offsets 0, 8, 16, 24, 32, 40, 48, 56, 64, 72, 80, and 88; offsets 0–23 evidence is in prior session artifacts and offsets 24–96 in this sequence. Exact source reconstruction remains incomplete because some evidence notes omit bodies and at least one prior note records only the identities.

## Outstanding
- Persist every public function body in a reconstructable raw export.
- Complete private function inventory and source capture (58 functions).
- Full effective EXECUTE matrix for public/private functions.
- Bounded dependency manifests and extension-owned object inventory.
- Authorized client-side PostgreSQL 17.11 schema-only dump, baseline reconstruction, full candidate SQL reconciliation, forward-only production delta, replay/integration tests and independent SHA-256 manifest.

Read-only query only; no production writes, grants, revokes, migrations, or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
