# Production private-function effective EXECUTE matrix — complete snapshot 2026-12-16

PostgreSQL 17.11, read-only query. The query returned all 58 private functions. Roles tested: anon, authenticated, service_role, postgres.

## Query
```sql
select p.oid,p.proname,pg_get_function_identity_arguments(p.oid) as identity_arguments,
 coalesce(p.proacl::text,'NULL (default ACL)') as raw_proacl,
 has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
 has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute,
 has_function_privilege('service_role',p.oid,'EXECUTE') as service_role_execute,
 has_function_privilege('postgres',p.oid,'EXECUTE') as postgres_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private' and p.prokind='f'
order by p.proname,p.oid;
```

## Complete matrix

Legend: A = anon; U = authenticated; S = service_role; P = postgres. ✓ execute privilege true, — false.

| Function | OID | A | U | S | P |
|---|---:|:---:|:---:|:---:|:---:|
| blog_can_manage | 21345 | — | ✓ | — | ✓ |
| blog_set_updated_at | 21364 | — | — | — | ✓ |
| can_access_sponsor_agreement | 18866 | — | — | — | ✓ |
| can_access_sponsor_agreement_object | 19072 | — | ✓ | — | ✓ |
| can_access_sponsor_mockup | 21245 | — | ✓ | — | ✓ |
| can_access_sponsor_workspace | 18850 | — | — | — | ✓ |
| can_manage_club_record | 17994 | — | — | — | ✓ |
| current_club_roles | 17886 | — | ✓ | — | ✓ |
| current_sponsor_record_id | 19540 | — | — | — | ✓ |
| enforce_homepage_hero_active_limit | 18620 | — | — | — | ✓ |
| guard_attendance_fixture_update | 19666 | — | — | — | ✓ |
| is_active_platform_admin | 17763 | — | ✓ | — | ✓ |
| kit_can_manage | 20694 | — | ✓ | — | ✓ |
| kit_can_read | 20695 | — | ✓ | — | ✓ |
| kit_guard_first_aid_update | 20704 | ✓ | ✓ | ✓ | ✓ |
| kit_guard_insert | 20698 | ✓ | ✓ | ✓ | ✓ |
| kit_guard_item_update | 20700 | ✓ | ✓ | ✓ | ✓ |
| kit_guard_movement | 20702 | ✓ | ✓ | ✓ | ✓ |
| kit_is_coach | 20696 | — | ✓ | — | ✓ |
| kit_is_writer | 20697 | — | ✓ | — | ✓ |
| kit_notify_attention | 20728 | ✓ | ✓ | ✓ | ✓ |
| kp_adjust_variant_inventory | 22333 | — | ✓ | — | ✓ |
| kp_initialize_variant_inventory | 22331 | — | — | — | ✓ |
| kp_is_creator_member | 22191 | — | ✓ | — | ✓ |
| kp_is_marketplace_admin | 22190 | — | ✓ | — | ✓ |
| kp_review_creator_application | 22326 | — | ✓ | — | ✓ |
| kp_review_product | 22335 | — | ✓ | — | ✓ |
| kp_submit_product_for_review | 22334 | — | ✓ | — | ✓ |
| on_auth_user_created | 17761 | — | — | — | ✓ |
| role_can_approve_record | 20739 | — | — | — | ✓ |
| role_can_manage_record | 17932 | — | — | — | ✓ |
| secretary_actor_can_manage | 18318 | — | ✓ | — | ✓ |
| secretary_edit_distance | 18322 | — | — | — | ✓ |
| shop_adjust_stock_impl | 21855 | — | ✓ | — | ✓ |
| shop_can_manage | 21760 | — | ✓ | — | ✓ |
| shop_checkout_rate_limit | 21777 | — | — | ✓ | ✓ |
| shop_fulfillment_events_immutable | 21961 | — | — | — | ✓ |
| shop_guard_reserved_stock | 21778 | — | — | — | ✓ |
| shop_log_stock_movement | 21847 | — | — | — | ✓ |
| shop_mark_fulfilled_impl | 21856 | — | ✓ | — | ✓ |
| shop_set_estimated_fulfillment_dates | 21973 | — | — | — | ✓ |
| shop_set_product_audit_fields | 21685 | — | — | — | ✓ |
| shop_stock_movements_immutable | 21845 | — | — | — | ✓ |
| sponsor_can_read_agreement_path | 19556 | — | ✓ | — | ✓ |
| sponsor_can_read_tagged_media_path | 19557 | — | ✓ | — | ✓ |
| sponsor_eval_can_manage | 19035 | — | — | — | ✓ |
| sponsor_proposal_immutable_guard | 19078 | — | — | — | ✓ |
| sponsor_proposal_version_guard | 19080 | — | — | — | ✓ |
| sponsor_workspace_guard | 18851 | — | — | — | ✓ |
| sync_public_sponsor | 21202 | — | — | — | ✓ |
| sync_public_sponsor_from_record | 21203 | — | — | — | ✓ |
| sync_public_sponsor_from_settings | 21204 | — | — | — | ✓ |
| touch_updated_at | 17758 | — | — | — | ✓ |
| user_has_active_club_role | 17940 | — | — | — | ✓ |
| valid_club_record_data | 17933 | — | — | — | ✓ |
| valid_coach_record_data | 18150 | — | — | — | ✓ |
| valid_tm_record_data | 17995 | — | — | — | ✓ |
| validate_home_attendance_fixture | 19664 | — | — | — | ✓ |

## Important interpretation
- All 58 rows are covered in this result.
- The four kit trigger functions and `kit_notify_attention` have NULL per-function ACLs and inherit default function privileges; effective privilege checks therefore report true for all four tested roles.
- These five are trigger routines. Their EXECUTE flag is not evidence that API callers can invoke them directly; PostgreSQL checks trigger-function EXECUTE when a trigger is created, and trigger invocation is governed by the trigger.
- Effective privilege results are for these named database roles. They do not model every possible role combination, SECURITY DEFINER call path, or application JWT identity.
- This matrix must be reconciled with schema ACLs, role membership options, and actual session authorization semantics.

No production writes, grants/revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
