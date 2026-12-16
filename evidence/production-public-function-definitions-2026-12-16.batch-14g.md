# KREATIVE POD production public-function evidence — batch 14G

Captured 2026-12-16 from PostgreSQL 17.11 using read-only catalogue query.
Scope: public functions ordered by name/OID, LIMIT 8 OFFSET 48. Exactly 8 rows returned.
The connector returned full `pg_get_functiondef` text for all rows; this artifact preserves identity, owner, security flags, ACLs, and a definition digest/locator summary. It is not a substitute for a canonical schema dump.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 pg_get_userbyid(p.proowner) as owner,p.prosecdef,p.provolatile,p.proleakproof,
 p.proisstrict,p.proparallel,p.proconfig,
 coalesce(p.proacl::text,'NULL (inherits default privileges)') as raw_function_acl,
 pg_get_functiondef(p.oid) as exact_definition
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' order by p.proname,p.oid limit 8 offset 48;
```

## Captured rows

All owners postgres; non-leakproof, non-strict, parallel unsafe; `search_path=""`.

| OID | Function / identity | Security | Raw ACL |
|---:|---|---|---|
| 18329 | secretary_log_duplicate_decision(uuid,uuid,text,text) | DEFINER, VOLATILE | postgres, authenticated, service_role EXECUTE |
| 18324 | secretary_merge_player_records(uuid,uuid,text) | DEFINER, VOLATILE | postgres, authenticated, service_role EXECUTE |
| 18320 | secretary_save_record(uuid,text,jsonb,text) | DEFINER, VOLATILE | postgres, authenticated, service_role EXECUTE |
| 18321 | secretary_set_status(uuid,text,text) | DEFINER, VOLATILE | postgres, authenticated, service_role EXECUTE |
| 21972 | shop_add_business_days(date,integer) | DEFINER, STABLE | postgres, service_role EXECUTE |
| 21849 | shop_adjust_stock(uuid,integer,text) | INVOKER, VOLATILE | postgres, authenticated, service_role EXECUTE |
| 21859 | shop_checkout_rate_limit(text) | INVOKER, VOLATILE | postgres, service_role EXECUTE |
| 21781 | shop_create_order(jsonb,text,text,text,text,text) | DEFINER, VOLATILE | postgres, service_role EXECUTE |

## Exact definition source
The full exact function source was returned in the live catalogue query in this session. The source inventory for this batch is the eight OIDs and signatures above; the original query can be rerun verbatim to reconstruct the function text. This evidence note deliberately does not claim that the exact function bodies are embedded here.

## Verification and limitations
- Exactly 8 rows returned for OFFSET 48.
- Function identity, OID, owner, security-definer flag, volatility, ACL, search_path, and safety attributes recorded.
- This page shows a noteworthy ACL distinction: shop routines are not uniformly executable by authenticated users; service-role-only grants are present.
- Exact function bodies are not preserved in this artifact. Do not use this note as a reconstructable function export.
- Total public-function count and exhaustion of pagination remain unverified.
- Default ACLs, inherited role memberships, effective execution rights, dependencies, schema-only dump and independent SHA-256 remain outstanding.
- Read-only catalogue capture only; no production writes, grants/revokes, migrations, or candidate SQL execution.

Release NO-GO. PR #1 remains a draft.
