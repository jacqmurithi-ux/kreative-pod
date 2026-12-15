# KREATIVE POD — production ACL evidence (batch 01)

**Captured:** 2026-12-15  
**Project:** `owvvimydkjsjlrmnzvdi`  
**Database:** PostgreSQL 17.11 (project metadata previously reported 17.11.0.003, ACTIVE_HEALTHY)  
**Branch:** `fix/production-baseline-reconciliation`  
**Method:** Read-only catalogue queries against `pg_class`, `pg_namespace`, and `pg_proc`.  
**Scope:** Marketplace relations and private `kp_*` functions only. No row data queried.

## Relation ACLs and RLS flags

The following exact `relacl` values were returned. Table owners are `postgres`; all listed base relations have RLS enabled and FORCE RLS disabled.

| Relation | ACL |
|---|---|
| private.kp_creator_application_notes | `{postgres=arwdDxtm/postgres}` |
| private.kp_inventory_events | `{postgres=arwdDxtm/postgres}` |
| private.kp_marketplace_admins | `{postgres=arwdDxtm/postgres}` |
| private.kp_marketplace_audit | `{postgres=arwdDxtm/postgres}` |
| public.kp_categories | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,anon=r/postgres,authenticated=r/postgres}` |
| public.kp_creator_applications | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}` |
| public.kp_creator_members | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres}` |
| public.kp_creators | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}` |
| public.kp_product_variants | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}` |
| public.kp_products | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}` |
| public.kp_variant_inventory | `{postgres=arwdDxtm/postgres,service_role=arwdDxtm/postgres,authenticated=r/postgres,anon=r/postgres}` |

Index relations also appeared in the catalogue with default ACLs and owner `postgres`. Their names and definitions are captured separately in the index inventory; they do not have RLS enabled.

## Private function ACLs

All seven functions below are owned by `postgres`, SECURITY DEFINER, and have function configuration `search_path=""`.

| Function | Identity arguments | Result | Exact ACL |
|---|---|---|---|
| private.kp_adjust_variant_inventory | `p_variant_id uuid, p_delta integer, p_reason text` | jsonb | `{postgres=X/postgres,authenticated=X/postgres}` |
| private.kp_initialize_variant_inventory | none | trigger | `{postgres=X/postgres}` |
| private.kp_is_creator_member | `p_creator_id uuid` | boolean | `{postgres=X/postgres,authenticated=X/postgres}` |
| private.kp_is_marketplace_admin | none | boolean | `{postgres=X/postgres,authenticated=X/postgres}` |
| private.kp_review_creator_application | `p_application_id uuid, p_decision text, p_creator_slug text, p_reviewer_note text` | jsonb | `{postgres=X/postgres,authenticated=X/postgres}` |
| private.kp_review_product | `p_product_id uuid, p_decision text, p_note text` | jsonb | `{postgres=X/postgres,authenticated=X/postgres}` |
| private.kp_submit_product_for_review | `p_product_id uuid` | jsonb | `{postgres=X/postgres,authenticated=X/postgres}` |

## Query provenance

Relation ACL query:
```sql
select n.nspname as schema_name, c.relname as object_name, c.relkind,
       pg_get_userbyid(c.relowner) as owner,
       coalesce(c.relacl::text,'(default)') as acl,
       c.relrowsecurity, c.relforcerowsecurity
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
where n.nspname in ('public','private')
  and c.relname like 'kp\\_%' escape '\\'
order by n.nspname,c.relname;
```

Function ACL query:
```sql
select n.nspname as schema_name, p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       pg_get_function_result(p.oid) as result_type,
       pg_get_userbyid(p.proowner) as owner,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig, ','),'(none)') as function_config,
       coalesce(p.proacl::text,'(default ACL)') as acl
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private'
  and p.proname like 'kp\\_%' escape '\\'
order by p.proname;
```

## Still outstanding

This is a verified ACL evidence batch, not the complete ACL/dependency export. Remaining captures: schema ACLs, role attributes and memberships, default privileges, sequence ACLs/definitions, full function source definitions, dependencies, and any additional dependent views/triggers/policies. Exact ACL extraction must also account for default privileges and inherited role grants before drawing a final effective-access conclusion.

No production DDL/DML, role changes, administrator provisioning, candidate SQL edits, merge, or deployment was performed. PR #1 remains draft; release remains **NO-GO**.
