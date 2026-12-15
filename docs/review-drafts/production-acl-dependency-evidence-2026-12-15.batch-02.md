# KREATIVE POD — production ACL and dependency evidence, batch 02

**Capture date:** 2026-12-15  
**Project:** `owvvimydkjsjlrmnzvdi`  
**Database:** PostgreSQL 17.11 (project metadata previously reported 17.11.0.003, ACTIVE_HEALTHY)  
**Branch:** `fix/production-baseline-reconciliation`  
**Scope:** Read-only catalogue queries. No business rows queried. No production writes.

## 1. Schema ownership and ACLs

Exact catalogue results:

| Schema | Owner | ACL |
|---|---|---|
| private | postgres | `{postgres=UC/postgres,authenticated=U/postgres,service_role=U/postgres}` |
| public | pg_database_owner | `{pg_database_owner=UC/pg_database_owner,=U/pg_database_owner,postgres=U/pg_database_owner,anon=U/pg_database_owner,authenticated=U/pg_database_owner,service_role=U/pg_database_owner}` |

The empty grantee in the public ACL represents PUBLIC. Do not normalize this away when reconstructing grants.

## 2. Relevant role attributes and memberships

The query returned these roles and memberships. `member_of` is the granted role (the role ID in `pg_auth_members.roleid`); the listed role is the member.

| Role | Login | Superuser | Inherit | Create role | Create DB | Bypass RLS | Member of |
|---|---:|---:|---:|---:|---:|---:|---|
| anon | no | no | yes | no | no | no | authenticator; postgres (admin option true); supabase_realtime_admin |
| authenticated | no | no | yes | no | no | no | authenticator; postgres (admin option true); supabase_realtime_admin |
| authenticator | yes | no | no | no | no | no | postgres (admin option true); supabase_storage_admin |
| dashboard_user | no | no | yes | yes | yes | no | none returned |
| pg_database_owner | no | no | yes | no | no | no | none returned |
| postgres | yes | no | yes | yes | yes | yes | none returned |
| service_role | no | no | yes | no | no | yes | authenticator; postgres (admin option true); supabase_realtime_admin |
| supabase_admin | yes | yes | yes | yes | yes | yes | none returned |

This is the exact limited role set requested by the query, not a full role inventory. Memberships for other platform roles are not covered here. No role membership or role attribute was changed.

## 3. Default privileges

The exact query included owner role, object type and ACL to disambiguate the multiple rows:

| Schema | Owner role | Object type | ACL |
|---|---|---|---|
| public | postgres | sequences (S) | `{postgres=rwU/postgres,anon=rwU/postgres,authenticated=rwU/postgres,service_role=rwU/postgres}` |
| public | postgres | functions (f) | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| public | postgres | tables (r) | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |
| public | supabase_admin | sequences (S) | `{postgres=rwU/supabase_admin,anon=rwU/supabase_admin,authenticated=rwU/supabase_admin,service_role=rwU/supabase_admin}` |
| public | supabase_admin | functions (f) | `{postgres=X/supabase_admin,anon=X/supabase_admin,authenticated=X/supabase_admin,service_role=X/supabase_admin}` |
| public | supabase_admin | tables (r) | `{postgres=arwdDxtm/supabase_admin,anon=arwdDxtm/supabase_admin,authenticated=arwdDxtm/supabase_admin,service_role=arwdDxtm/supabase_admin}` |

No default-privilege rows for the private schema or global scope were returned by the scoped query. This must not be interpreted as proof that no platform-wide defaults exist outside the queried owners/schemas.

## 4. Sequences

The catalogue query against `pg_sequences` for names matching `kp_%` in public/private returned an empty result. Therefore no sequence with a `kp_*` name was found in those schemas. This does not establish that no non-prefixed sequence is referenced by marketplace objects; sequence dependencies and ownership links remain to be captured separately.

## 5. Extensions

| Extension | Version | Schema |
|---|---:|---|
| pg_cron | 1.6.4 | pg_catalog |
| pg_net | 0.20.4 | extensions |
| pg_stat_statements | 1.11 | extensions |
| pgcrypto | 1.3 | extensions |
| plpgsql | 1.0 | pg_catalog |
| supabase_vault | 0.3.1 | vault |
| uuid-ossp | 1.1 | extensions |

## 6. Dependency query limitation

A catalogue query joining `pg_depend` through `pg_rewrite` to relation objects, scoped to marketplace-named source/referenced relations and public/private schemas, returned no rows. This is only a view/rewrite dependency check. It is **not** a complete `pg_depend` export and does not establish absence of foreign-key, function, type, trigger, sequence, extension or other object dependencies.

## 7. Query definitions

Schema ACL:
```sql
select n.nspname, pg_get_userbyid(n.nspowner), coalesce(n.nspacl::text,'(default ACL)')
from pg_namespace n where n.nspname in ('public','private');
```

Role memberships:
```sql
select r.rolname,r.rolcanlogin,r.rolsuper,r.rolinherit,r.rolcreaterole,
       r.rolcreatedb,r.rolbypassrls,m.member::regrole,m.admin_option
from pg_roles r left join pg_auth_members m on m.roleid=r.oid
where r.rolname in ('anon','authenticated','service_role','authenticator',
                    'postgres','supabase_admin','dashboard_user','pg_database_owner');
```

Default privileges:
```sql
select coalesce(n.nspname,'(global)'),pg_get_userbyid(d.defaclrole),
       d.defaclobjtype,d.defaclacl::text
from pg_default_acl d left join pg_namespace n on n.oid=d.defaclnamespace
where d.defaclnamespace=0 or n.nspname in ('public','private');
```

Sequences:
```sql
select schemaname,sequencename,sequenceowner,data_type,start_value,min_value,
       max_value,increment_by,cycle
from pg_sequences
where schemaname in ('public','private') and sequencename like 'kp_%';
```

Extensions:
```sql
select e.extname,e.extversion,n.nspname
from pg_extension e join pg_namespace n on n.oid=e.extnamespace;
```

## 8. Remaining evidence gaps

- Full definitions and ACLs for all functions, including non-`kp_*` dependencies.
- Full `pg_depend` coverage for all marketplace tables, functions, types, triggers, indexes, sequences and policies.
- Exact sequence catalogue and ACL capture including sequences not named `kp_*`.
- Complete relation columns/defaults, constraints, indexes, policies and trigger export in one reproducible sanitized artifact.
- Full role inventory and all relevant role memberships/default privileges.
- A reconstructed PG17.11 baseline and test execution.

**Safety:** No production DDL/DML, role changes, administrator provisioning, candidate SQL edits, merge, or deployment. PR #1 remains draft. Existing Timau Union FC shop remains untouched. Release remains **NO-GO**.
