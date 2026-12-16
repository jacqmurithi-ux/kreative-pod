# Production routine ACL evidence — batch 006 (ordinals 101–120)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog query ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default status, expanded grantor/grantee/EXECUTE/grantability, schema USAGE and effective EXECUTE.
- All owners are `postgres`; all explicit entries are non-grantable and granted by postgres; postgres effective EXECUTE is true for all rows.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 101 | `public.media_set_fan_photo_status(uuid,boolean,boolean,boolean,boolean,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 102 | `public.media_set_social_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 103 | `public.media_set_sponsor_shares(text,uuid,uuid[],text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 104 | `public.record_event(text,uuid,text)` | `{postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | Yes | Yes | Yes |
| 105 | `public.secretary_find_player_duplicates(text,date,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 106 | `public.secretary_get_workspace()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 107 | `public.secretary_log_duplicate_decision(uuid,uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 108 | `public.secretary_merge_player_records(uuid,uuid,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 109 | `public.secretary_save_record(uuid,text,jsonb,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 110 | `public.secretary_set_status(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 111 | `public.shop_add_business_days(date,integer)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 112 | `public.shop_adjust_stock(uuid,integer,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 113 | `public.shop_checkout_rate_limit(text)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 114 | `public.shop_create_order(jsonb,text,text,text,text,text)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 115 | `public.shop_expire_orders()` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 116 | `public.shop_finalize_payment(text,bigint,text,jsonb)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 117 | `public.shop_manager_access()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 118 | `public.shop_mark_fulfilled(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 119 | `public.shop_update_fulfillment(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 120 | `public.social_monthly_summary()` | `{postgres=X/postgres,service_role=X/postgres,authenticated=X/postgres}` | No | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role throughout this page.

## Notes and limits

- `X` denotes EXECUTE.
- Ordinal 104 is the only routine in this page granting anon EXECUTE directly.
- Shop checkout/payment/order/expiry functions at ordinals 111 and 113–116 are service_role-only among API roles in this ACL snapshot. Do not change these privileges based on this evidence alone.
- Effective privilege includes membership/inheritance and is distinct from direct ACL entries.
- This bounded page does not complete default ACL creator/role reconciliation, role-membership closure or protected schema-dump comparison.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
