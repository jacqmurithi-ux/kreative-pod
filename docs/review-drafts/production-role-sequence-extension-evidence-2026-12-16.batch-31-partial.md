# Production role, sequence, default-ACL and extension captures — batch 31 (partial)

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- All SQL below was read-only catalogue inspection. No application rows queried and no production writes.

## 1. Complete direct role-membership edges

Query:

```sql
select m.member::regrole as member_role,
       m.roleid::regrole as granted_role,
       m.admin_option,m.inherit_option,m.set_option
from pg_auth_members m
order by m.member::regrole::text,m.roleid::regrole::text;
```

The query returned 24 direct edges. Full records:

| Member | Granted role | ADMIN | INHERIT | SET |
|---|---|---:|---:|---:|
| authenticator | anon | false | false | true |
| authenticator | authenticated | false | false | true |
| authenticator | service_role | false | false | true |
| pg_monitor | pg_read_all_settings | false | true | true |
| pg_monitor | pg_read_all_stats | false | true | true |
| pg_monitor | pg_stat_scan_tables | false | true | true |
| postgres | anon | true | true | true |
| postgres | authenticated | true | true | true |
| postgres | authenticator | true | true | true |
| postgres | pg_create_subscription | true | true | true |
| postgres | pg_monitor | true | true | true |
| postgres | pg_read_all_data | true | true | true |
| postgres | pg_signal_backend | true | true | true |
| postgres | service_role | true | true | true |
| postgres | supabase_privileged_role | false | true | true |
| supabase_etl_admin | pg_monitor | false | true | true |
| supabase_etl_admin | pg_read_all_data | false | true | true |
| supabase_etl_admin | supabase_privileged_role | false | true | true |
| supabase_read_only_user | pg_monitor | false | true | true |
| supabase_read_only_user | pg_read_all_data | false | true | true |
| supabase_realtime_admin | anon | false | false | true |
| supabase_realtime_admin | authenticated | false | false | true |
| supabase_realtime_admin | service_role | false | false | true |
| supabase_storage_admin | authenticator | false | false | true |

This is the complete direct edge set returned by pg_auth_members, not a computed transitive closure.

## 2. Sequence inventory — scoped query result

Query inspected sequences in public/private and sequence ownership dependencies referencing kp_* tables. Returned rows were all in private and none was owned by a marketplace kp_* relation.

Returned sequences and owner/ownership:
- private.analytics_events_id_seq — owner postgres; owned by private.analytics_events.id
- private.audit_events_id_seq — owner postgres; owned by private.audit_events.id
- private.club_financial_audit_id_seq — owner postgres; no owned table/column resolved by the query
- private.club_record_audit_id_seq — owner postgres; no owned table/column resolved by the query
- private.homepage_hero_audit_id_seq — owner postgres; no owned table/column resolved by the query
- private.media_record_audit_id_seq — owner postgres; no owned table/column resolved by the query
- private.sponsor_proposal_versions_id_seq — owner postgres; no owned table/column resolved by the query
- private.sponsor_workspace_audit_id_seq — owner postgres; no owned table/column resolved by the query
- private.tm_record_audit_id_seq — owner postgres; no owned table/column resolved by the query

For analytics_events_id_seq and audit_events_id_seq, postgres had SELECT, UPDATE and USAGE. The other seven returned USAGE for postgres. No marketplace kp_* sequence was returned. This does not constitute a full database sequence inventory or include sequence parameters such as start, increment, min/max, cache, cycle, last_value or exact CREATE SEQUENCE DDL.

## 3. Default ACL raw capture — partial

Query scoped to creator roles postgres and supabase_admin, schemas public/private and global defaults:

```sql
select d.defaclrole::regrole creator_role,
       coalesce(n.nspname,'<all schemas>') schema_name,
       d.defaclobjtype object_type,d.defaclacl::text raw_acl,
       coalesce(gr.rolname,'PUBLIC') grantee,
       x.privilege_type,x.is_grantable
from pg_default_acl d
left join pg_namespace n on n.oid=d.defaclnamespace
cross join lateral aclexplode(d.defaclacl) x
left join pg_roles gr on gr.oid=x.grantee
where d.defaclrole in
 (select oid from pg_roles where rolname in ('postgres','supabase_admin'))
  and (n.nspname in ('public','private') or d.defaclnamespace=0)
order by creator_role,schema_name,object_type,grantee,x.privilege_type;
```

Raw ACL strings returned:
- supabase_admin / public / sequences (S): `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}`
- supabase_admin / public / functions (f): `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}`
- supabase_admin / public / relations (r): `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}`
- postgres / public / sequences (S): `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}`
- postgres / public / functions (f): `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
- postgres / public / relations (r): `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}`

The raw ACLs are recorded, but the result has not been independently cross-checked against every applicable role/schema/object-class combination. No private-schema default ACL row appeared in this returned result. Do not infer that creator roles not included in this query have no defaults.

## 4. Installed extensions

Query:

```sql
select e.extname,e.extversion,n.nspname extension_schema,
       pg_get_userbyid(e.extowner) owner_name
from pg_extension e
join pg_namespace n on n.oid=e.extnamespace
order by e.extname;
```

Returned:
- pg_cron 1.6.4 — pg_catalog — supabase_admin
- pg_net 0.20.4 — extensions — supabase_admin
- pg_stat_statements 1.11 — extensions — postgres
- pgcrypto 1.3 — extensions — postgres
- plpgsql 1.0 — pg_catalog — supabase_admin
- supabase_vault 0.3.1 — vault — supabase_admin
- uuid-ossp 1.1 — extensions — postgres

## Remaining limitations

- No recursive effective privilege closure has been calculated.
- Default ACLs need per-role/per-object-class exact raw captures and completeness proof.
- Sequence DDL/parameters and complete ACLs remain outstanding; the scoped result only found nine private sequences and no kp_*-owned sequence.
- Extension dependency membership and extension-owned objects have not been exported.
- Bounded object dependency manifests and verbatim policy/function exports remain outstanding.
- No PostgreSQL 17.11 replay, integration tests or SHA-256 manifest has been produced.
- This file is evidence, not a reconstructable sanitized baseline.