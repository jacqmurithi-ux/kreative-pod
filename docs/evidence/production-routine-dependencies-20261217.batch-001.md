# Production routine dependency evidence — batch 001 (routine ordinals 1–40)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc` and `pg_namespace`.
- Routine ordering: schema, routine name, identity arguments, OID.
- Retained dependent catalog/OID/subobject ID, referenced catalog/OID/subobject ID, dependency type, language and exact identity-qualified routine name.
- The catalog query returned 40 routines and 65 dependency rows for this page (40 schema-membership edges and 25 language-membership edges).

| Ordinal | Routine OID | Exact routine identity | Dependent catalog/OID/subid | Referenced catalog/OID/subid | deptype | Referenced description |
|---:|---:|---|---|---|:---:|---|
| 1 | 21345 | `private.blog_can_manage()` | pg_proc/21345/0 | pg_namespace/17636/0 | n | schema private |
| 2 | 21364 | `private.blog_set_updated_at()` | pg_proc/21364/0 | pg_language/13619/0 | n | language plpgsql |
| 2 | 21364 | `private.blog_set_updated_at()` | pg_proc/21364/0 | pg_namespace/17636/0 | n | schema private |
| 3 | 18866 | `private.can_access_sponsor_agreement(_agreement_id uuid)` | pg_proc/18866/0 | pg_namespace/17636/0 | n | schema private |
| 4 | 19072 | `private.can_access_sponsor_agreement_object(_name text, _operation text)` | pg_proc/19072/0 | pg_language/13619/0 | n | language plpgsql |
| 4 | 19072 | `private.can_access_sponsor_agreement_object(_name text, _operation text)` | pg_proc/19072/0 | pg_namespace/17636/0 | n | schema private |
| 5 | 21245 | `private.can_access_sponsor_mockup(_name text, _operation text)` | pg_proc/21245/0 | pg_language/13619/0 | n | language plpgsql |
| 5 | 21245 | `private.can_access_sponsor_mockup(_name text, _operation text)` | pg_proc/21245/0 | pg_namespace/17636/0 | n | schema private |
| 6 | 18850 | `private.can_access_sponsor_workspace(_area text)` | pg_proc/18850/0 | pg_language/13619/0 | n | language plpgsql |
| 6 | 18850 | `private.can_access_sponsor_workspace(_area text)` | pg_proc/18850/0 | pg_namespace/17636/0 | n | schema private |
| 7 | 17994 | `private.can_manage_club_record(_roles text[], _is_platform_admin boolean, _created_by uuid)` | pg_proc/17994/0 | pg_language/13619/0 | n | language plpgsql |
| 7 | 17994 | `private.can_manage_club_record(_roles text[], _is_platform_admin boolean, _created_by uuid)` | pg_proc/17994/0 | pg_namespace/17636/0 | n | schema private |
| 8 | 17886 | `private.current_club_roles()` | pg_proc/17886/0 | pg_namespace/17636/0 | n | schema private |
| 9 | 19540 | `private.current_sponsor_record_id()` | pg_proc/19540/0 | pg_namespace/17636/0 | n | schema private |
| 10 | 18620 | `private.enforce_homepage_hero_active_limit()` | pg_proc/18620/0 | pg_language/13619/0 | n | language plpgsql |
| 10 | 18620 | `private.enforce_homepage_hero_active_limit()` | pg_proc/18620/0 | pg_namespace/17636/0 | n | schema private |
| 11 | 19666 | `private.guard_attendance_fixture_update()` | pg_proc/19666/0 | pg_language/13619/0 | n | language plpgsql |
| 11 | 19666 | `private.guard_attendance_fixture_update()` | pg_proc/19666/0 | pg_namespace/17636/0 | n | schema private |
| 12 | 17763 | `private.is_active_platform_admin(_user_id uuid)` | pg_proc/17763/0 | pg_namespace/17636/0 | n | schema private |
| 13 | 20694 | `private.kit_can_manage()` | pg_proc/20694/0 | pg_namespace/17636/0 | n | schema private |
| 14 | 20695 | `private.kit_can_read()` | pg_proc/20695/0 | pg_namespace/17636/0 | n | schema private |
| 15 | 20704 | `private.kit_guard_first_aid_update()` | pg_proc/20704/0 | pg_language/13619/0 | n | language plpgsql |
| 15 | 20704 | `private.kit_guard_first_aid_update()` | pg_proc/20704/0 | pg_namespace/17636/0 | n | schema private |
| 16 | 20698 | `private.kit_guard_insert()` | pg_proc/20698/0 | pg_language/13619/0 | n | language plpgsql |
| 16 | 20698 | `private.kit_guard_insert()` | pg_proc/20698/0 | pg_namespace/17636/0 | n | schema private |
| 17 | 20700 | `private.kit_guard_item_update()` | pg_proc/20700/0 | pg_language/13619/0 | n | language plpgsql |
| 17 | 20700 | `private.kit_guard_item_update()` | pg_proc/20700/0 | pg_namespace/17636/0 | n | schema private |
| 18 | 20702 | `private.kit_guard_movement()` | pg_proc/20702/0 | pg_language/13619/0 | n | language plpgsql |
| 18 | 20702 | `private.kit_guard_movement()` | pg_proc/20702/0 | pg_namespace/17636/0 | n | schema private |
| 19 | 20696 | `private.kit_is_coach()` | pg_proc/20696/0 | pg_namespace/17636/0 | n | schema private |
| 20 | 20697 | `private.kit_is_writer()` | pg_proc/20697/0 | pg_namespace/17636/0 | n | schema private |
| 21 | 20728 | `private.kit_notify_attention()` | pg_proc/20728/0 | pg_language/13619/0 | n | language plpgsql |
| 21 | 20728 | `private.kit_notify_attention()` | pg_proc/20728/0 | pg_namespace/17636/0 | n | schema private |
| 22 | 22333 | `private.kp_adjust_variant_inventory(p_variant_id uuid, p_delta integer, p_reason text)` | pg_proc/22333/0 | pg_language/13619/0 | n | language plpgsql |
| 22 | 22333 | `private.kp_adjust_variant_inventory(p_variant_id uuid, p_delta integer, p_reason text)` | pg_proc/22333/0 | pg_namespace/17636/0 | n | schema private |
| 23 | 22331 | `private.kp_initialize_variant_inventory()` | pg_proc/22331/0 | pg_language/13619/0 | n | language plpgsql |
| 23 | 22331 | `private.kp_initialize_variant_inventory()` | pg_proc/22331/0 | pg_namespace/17636/0 | n | schema private |
| 24 | 22191 | `private.kp_is_creator_member(p_creator_id uuid)` | pg_proc/22191/0 | pg_namespace/17636/0 | n | schema private |
| 25 | 22190 | `private.kp_is_marketplace_admin()` | pg_proc/22190/0 | pg_namespace/17636/0 | n | schema private |
| 26 | 22326 | `private.kp_review_creator_application(p_application_id uuid, p_decision text, p_creator_slug text, p_reviewer_note text)` | pg_proc/22326/0 | pg_language/13619/0 | n | language plpgsql |
| 26 | 22326 | `private.kp_review_creator_application(p_application_id uuid, p_decision text, p_creator_slug text, p_reviewer_note text)` | pg_proc/22326/0 | pg_namespace/17636/0 | n | schema private |
| 27 | 22335 | `private.kp_review_product(p_product_id uuid, p_decision text, p_note text)` | pg_proc/22335/0 | pg_language/13619/0 | n | language plpgsql |
| 27 | 22335 | `private.kp_review_product(p_product_id uuid, p_decision text, p_note text)` | pg_proc/22335/0 | pg_namespace/17636/0 | n | schema private |
| 28 | 22334 | `private.kp_submit_product_for_review(p_product_id uuid)` | pg_proc/22334/0 | pg_language/13619/0 | n | language plpgsql |
| 28 | 22334 | `private.kp_submit_product_for_review(p_product_id uuid)` | pg_proc/22334/0 | pg_namespace/17636/0 | n | schema private |
| 29 | 17761 | `private.on_auth_user_created()` | pg_proc/17761/0 | pg_language/13619/0 | n | language plpgsql |
| 29 | 17761 | `private.on_auth_user_created()` | pg_proc/17761/0 | pg_namespace/17636/0 | n | schema private |
| 30 | 20739 | `private.role_can_approve_record(_roles text[], _type text)` | pg_proc/20739/0 | pg_namespace/17636/0 | n | schema private |
| 31 | 17932 | `private.role_can_manage_record(_roles text[], _type text)` | pg_proc/17932/0 | pg_namespace/17636/0 | n | schema private |
| 32 | 18318 | `private.secretary_actor_can_manage()` | pg_proc/18318/0 | pg_namespace/17636/0 | n | schema private |
| 33 | 18322 | `private.secretary_edit_distance(a text, b text)` | pg_proc/18322/0 | pg_language/13619/0 | n | language plpgsql |
| 33 | 18322 | `private.secretary_edit_distance(a text, b text)` | pg_proc/18322/0 | pg_namespace/17636/0 | n | schema private |
| 34 | 21855 | `private.shop_adjust_stock_impl(_product_id uuid, _quantity_change integer, _reason text)` | pg_proc/21855/0 | pg_language/13619/0 | n | language plpgsql |
| 34 | 21855 | `private.shop_adjust_stock_impl(_product_id uuid, _quantity_change integer, _reason text)` | pg_proc/21855/0 | pg_namespace/17636/0 | n | schema private |
| 35 | 21760 | `private.shop_can_manage()` | pg_proc/21760/0 | pg_namespace/17636/0 | n | schema private |
| 36 | 21777 | `private.shop_checkout_rate_limit(_ip_hash text)` | pg_proc/21777/0 | pg_language/13619/0 | n | language plpgsql |
| 36 | 21777 | `private.shop_checkout_rate_limit(_ip_hash text)` | pg_proc/21777/0 | pg_namespace/17636/0 | n | schema private |
| 37 | 21961 | `private.shop_fulfillment_events_immutable()` | pg_proc/21961/0 | pg_language/13619/0 | n | language plpgsql |
| 37 | 21961 | `private.shop_fulfillment_events_immutable()` | pg_proc/21961/0 | pg_namespace/17636/0 | n | schema private |
| 38 | 21778 | `private.shop_guard_reserved_stock()` | pg_proc/21778/0 | pg_language/13619/0 | n | language plpgsql |
| 38 | 21778 | `private.shop_guard_reserved_stock()` | pg_proc/21778/0 | pg_namespace/17636/0 | n | schema private |
| 39 | 21847 | `private.shop_log_stock_movement()` | pg_proc/21847/0 | pg_language/13619/0 | n | language plpgsql |
| 39 | 21847 | `private.shop_log_stock_movement()` | pg_proc/21847/0 | pg_namespace/17636/0 | n | schema private |
| 40 | 21856 | `private.shop_mark_fulfilled_impl(_order_id uuid)` | pg_proc/21856/0 | pg_language/13619/0 | n | language plpgsql |
| 40 | 21856 | `private.shop_mark_fulfilled_impl(_order_id uuid)` | pg_proc/21856/0 | pg_namespace/17636/0 | n | schema private |

## Interpretation and limits

- All returned edges in this page have dependency type `n` (normal).
- The captured built-in dependencies are schema membership and, for procedural routines, language membership.
- No relation, other routine, type, or extension dependency edge was returned for these 40 routines in this `pg_depend` slice.
- This does not prove absence of source-level or dynamic SQL references. In particular, PL/pgSQL body references may not be represented as `pg_depend` edges.
- This is one bounded page only, not a complete routine dependency manifest. Reconcile with full function definitions and protected PostgreSQL 17.11 schema-only export.
- Read-only catalog evidence; no production writes, grants, revokes, or candidate migrations.
