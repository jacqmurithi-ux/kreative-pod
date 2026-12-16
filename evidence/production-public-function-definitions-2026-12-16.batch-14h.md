# KREATIVE POD production public-function evidence — batch 14H

Captured 2026-12-16 from PostgreSQL 17.11 using a read-only catalogue query.
Scope: public functions ordered by name/OID, LIMIT 8 OFFSET 72. Exactly 8 rows returned.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' order by p.proname,p.oid limit 8 offset 72;
```

## Captured rows

All eight owned by postgres; SECURITY DEFINER; VOLATILE; not leakproof; non-strict; parallel unsafe; `search_path=""`; raw ACL `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`.

| OID | Function | Identity arguments |
|---:|---|---|
| 19553 | sponsor_lead_get_link_options | none |
| 19541 | sponsor_lead_get_links | none |
| 19554 | sponsor_lead_get_portal_notifications | none |
| 18859 | sponsor_lead_get_workspace | none |
| 19549 | sponsor_lead_review_profile_edit | _edit_id uuid, _decision text, _reason text |
| 18860 | sponsor_lead_save_record | _table text, _id uuid, _data jsonb, _reason text |
| 19542 | sponsor_lead_set_user_link | _user_id uuid, _sponsor_record_id uuid, _link boolean, _reason text |
| 21249 | sponsor_mockup_set_status | _id uuid, _status text, _reason text |

## Definition retention
The live query returned full `pg_get_functiondef` values for all eight. This artifact preserves the exact query and identities/attributes, but does not embed the eight function bodies. It is therefore not a reconstructable function-source export. Re-run the query and persist the raw result through an authorized export path before treating source capture as complete.

## Verification and limitations
- Exactly 8 rows returned at OFFSET 72.
- No claim that public function pagination is exhausted; total count still needs an independent count and final-page check.
- Function default ACLs, inherited role memberships, and effective execution privileges remain separate tasks.
- Dependencies, PostgreSQL schema-only dump, baseline reconstruction, candidate reconciliation, replay tests and SHA-256 verification remain outstanding.
- Read-only catalogue query only. No production writes, grants/revokes, migrations or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
