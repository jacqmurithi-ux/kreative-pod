# KREATIVE POD production public-function evidence — batch 14I

Captured 2026-12-16, PostgreSQL 17.11, read-only.
Scope: public functions ordered by name/OID, LIMIT 8 OFFSET 88. Exactly 8 rows returned.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' order by p.proname,p.oid limit 8 offset 88;
```

## Captured identities and attributes

All owners postgres; all SECURITY DEFINER; non-leakproof, non-strict, parallel unsafe; `search_path=""`; raw ACL for all eight: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`.

| OID | Function | Identity arguments | Volatility |
|---:|---|---|---|
| 21185 | sponsor_public_settings_save | _record_id uuid, _show_on_public_wall boolean, _fan_offer_enabled boolean, _fan_offer_text text, _public_description text | VOLATILE |
| 19043 | sponsor_template_save | _name text, _kind text, _sections jsonb | VOLATILE |
| 19044 | sponsor_template_update | _id uuid, _name text, _kind text, _sections jsonb, _reason text | VOLATILE |
| 21159 | submit_sponsor_enquiry | p_name text, p_email text, p_business text, p_phone text, p_interests text[], p_message text, p_news_opt_in boolean, p_website_confirm text, p_form_started_ms bigint | VOLATILE |
| 18003 | tm_get_audit | _record_id uuid | STABLE |
| 18094 | tm_get_expenses | none | STABLE |
| 18099 | tm_review_expense | _expense_id uuid, _decision text, _reason text | VOLATILE |
| 18001 | tm_save_record | _record_id uuid, _section_key text, _data jsonb, _reason text | VOLATILE |

## Definition capture limitation
The catalogue query returned the complete `pg_get_functiondef` for each row in the live connector result. This evidence file preserves the query, OIDs, identities and attributes but does not inline all eight bodies. Do not treat this artifact as a reconstructable source export. A raw machine-readable catalogue export is still required.

## Verification
- Exactly 8 rows returned at OFFSET 88.
- No claim that pagination is exhausted.
- Default ACLs and role memberships are separately captured in other evidence notes.
- Effective EXECUTE coverage remains sampled, not complete.
- Dependencies, authorized client-side schema-only dump, baseline reconstruction, full candidate SQL reconciliation, replay/integration tests and independent SHA-256 remain outstanding.
- Read-only query only; no production writes, grants/revokes, migrations, or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
