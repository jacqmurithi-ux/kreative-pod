# Production routine ACL evidence — batch 002 (ordinals 21–40)

- Capture date: 2026-12-17
- Project: `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query over `pg_proc` and `pg_namespace`, ordered by schema, routine name, identity arguments, OID.
- Captured raw `proacl`, NULL/default status, expanded ACL grantor/grantee/EXECUTE/grantability, schema USAGE and effective EXECUTE for anon/authenticated/service_role/postgres.
- All owners in this page are `postgres`; every expanded ACL entry is non-grantable and granted by postgres.

| Ordinal | Routine | Raw ACL | Built-in default? | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---|---:|---:|---:|
| 21 | `private.kit_notify_attention()` | NULL | Yes | Yes* | Yes | Yes |
| 22 | `private.kp_adjust_variant_inventory(uuid,integer,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 23 | `private.kp_initialize_variant_inventory()` | `{postgres=X/postgres}` | No | No | No | No |
| 24 | `private.kp_is_creator_member(uuid)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 25 | `private.kp_is_marketplace_admin()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 26 | `private.kp_review_creator_application(uuid,text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 27 | `private.kp_review_product(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 28 | `private.kp_submit_product_for_review(uuid)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 29 | `private.on_auth_user_created()` | `{postgres=X/postgres}` | No | No | No | No |
| 30 | `private.role_can_approve_record(text[],text)` | `{postgres=X/postgres}` | No | No | No | No |
| 31 | `private.role_can_manage_record(text[],text)` | `{postgres=X/postgres}` | No | No | No | No |
| 32 | `private.secretary_actor_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 33 | `private.secretary_edit_distance(text,text)` | `{postgres=X/postgres}` | No | No | No | No |
| 34 | `private.shop_adjust_stock_impl(uuid,integer,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 35 | `private.shop_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 36 | `private.shop_checkout_rate_limit(text)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | No | Yes |
| 37 | `private.shop_fulfillment_events_immutable()` | `{postgres=X/postgres}` | No | No | No | No |
| 38 | `private.shop_guard_reserved_stock()` | `{postgres=X/postgres}` | No | No | No | No |
| 39 | `private.shop_log_stock_movement()` | `{postgres=X/postgres}` | No | No | No | No |
| 40 | `private.shop_mark_fulfilled_impl(uuid)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |

`X` means EXECUTE. Effective EXECUTE for `postgres` is true for every row. The `private` schema has USAGE=false for anon and USAGE=true for authenticated and service_role on every row.

`* `anon` has effective EXECUTE on ordinal 21 via PUBLIC due to NULL `proacl` and the built-in function ACL. However, anon lacks USAGE on `private`; this does not establish that anon can call the schema-qualified routine.

## Interpretation and limits

- Preserve raw NULL ACL and expanded built-in default separately. NULL is not equivalent to an empty ACL.
- `has_function_privilege` includes role membership/inheritance; effective privilege is not the same as a direct ACL grant.
- This is a bounded 20-routine page only. Default ACL creator/role reconciliation, membership paths, full 166-routine coverage and protected-dump reconciliation remain open.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
