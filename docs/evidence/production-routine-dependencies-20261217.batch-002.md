# Production routine dependency evidence — batch 002 (routine ordinals 41–60)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Retained dependent catalog/OID/subobject, referenced catalog/OID/subobject, dependency type, and object description.
- Query returned 20 routines and 40 dependency edges: schema membership for each routine and language membership for each PL/pgSQL routine.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 41 | 21973 | `private.shop_set_estimated_fulfillment_dates()` | plpgsql | pg_proc/21973/0 | pg_language/13619/0 | n | language plpgsql |
| 41 | 21973 | `private.shop_set_estimated_fulfillment_dates()` | plpgsql | pg_proc/21973/0 | pg_namespace/17636/0 | n | schema private |
| 42 | 21685 | `private.shop_set_product_audit_fields()` | plpgsql | pg_proc/21685/0 | pg_language/13619/0 | n | language plpgsql |
| 42 | 21685 | `private.shop_set_product_audit_fields()` | plpgsql | pg_proc/21685/0 | pg_namespace/17636/0 | n | schema private |
| 43 | 21845 | `private.shop_stock_movements_immutable()` | plpgsql | pg_proc/21845/0 | pg_language/13619/0 | n | language plpgsql |
| 43 | 21845 | `private.shop_stock_movements_immutable()` | plpgsql | pg_proc/21845/0 | pg_namespace/17636/0 | n | schema private |
| 44 | 19556 | `private.sponsor_can_read_agreement_path(_name text)` | sql | pg_proc/19556/0 | pg_namespace/17636/0 | n | schema private |
| 45 | 19557 | `private.sponsor_can_read_tagged_media_path(_name text)` | sql | pg_proc/19557/0 | pg_namespace/17636/0 | n | schema private |
| 46 | 19035 | `private.sponsor_eval_can_manage()` | sql | pg_proc/19035/0 | pg_namespace/17636/0 | n | schema private |
| 47 | 19078 | `private.sponsor_proposal_immutable_guard()` | plpgsql | pg_proc/19078/0 | pg_language/13619/0 | n | language plpgsql |
| 47 | 19078 | `private.sponsor_proposal_immutable_guard()` | plpgsql | pg_proc/19078/0 | pg_namespace/17636/0 | n | schema private |
| 48 | 19080 | `private.sponsor_proposal_version_guard()` | plpgsql | pg_proc/19080/0 | pg_language/13619/0 | n | language plpgsql |
| 48 | 19080 | `private.sponsor_proposal_version_guard()` | plpgsql | pg_proc/19080/0 | pg_namespace/17636/0 | n | schema private |
| 49 | 18851 | `private.sponsor_workspace_guard()` | plpgsql | pg_proc/18851/0 | pg_language/13619/0 | n | language plpgsql |
| 49 | 18851 | `private.sponsor_workspace_guard()` | plpgsql | pg_proc/18851/0 | pg_namespace/17636/0 | n | schema private |
| 50 | 21202 | `private.sync_public_sponsor(_record_id uuid)` | plpgsql | pg_proc/21202/0 | pg_language/13619/0 | n | language plpgsql |
| 50 | 21202 | `private.sync_public_sponsor(_record_id uuid)` | plpgsql | pg_proc/21202/0 | pg_namespace/17636/0 | n | schema private |
| 51 | 21203 | `private.sync_public_sponsor_from_record()` | plpgsql | pg_proc/21203/0 | pg_language/13619/0 | n | language plpgsql |
| 51 | 21203 | `private.sync_public_sponsor_from_record()` | plpgsql | pg_proc/21203/0 | pg_namespace/17636/0 | n | schema private |
| 52 | 21204 | `private.sync_public_sponsor_from_settings()` | plpgsql | pg_proc/21204/0 | pg_language/13619/0 | n | language plpgsql |
| 52 | 21204 | `private.sync_public_sponsor_from_settings()` | plpgsql | pg_proc/21204/0 | pg_namespace/17636/0 | n | schema private |
| 53 | 17758 | `private.touch_updated_at()` | plpgsql | pg_proc/17758/0 | pg_language/13619/0 | n | language plpgsql |
| 53 | 17758 | `private.touch_updated_at()` | plpgsql | pg_proc/17758/0 | pg_namespace/17636/0 | n | schema private |
| 54 | 17940 | `private.user_has_active_club_role(_user_id uuid, _role text)` | sql | pg_proc/17940/0 | pg_namespace/17636/0 | n | schema private |
| 55 | 17933 | `private.valid_club_record_data(_type text, _data jsonb)` | plpgsql | pg_proc/17933/0 | pg_language/13619/0 | n | language plpgsql |
| 55 | 17933 | `private.valid_club_record_data(_type text, _data jsonb)` | plpgsql | pg_proc/17933/0 | pg_namespace/17636/0 | n | schema private |
| 56 | 18150 | `private.valid_coach_record_data(_section text, _data jsonb)` | plpgsql | pg_proc/18150/0 | pg_language/13619/0 | n | language plpgsql |
| 56 | 18150 | `private.valid_coach_record_data(_section text, _data jsonb)` | plpgsql | pg_proc/18150/0 | pg_namespace/17636/0 | n | schema private |
| 57 | 17995 | `private.valid_tm_record_data(_s text, _d jsonb)` | plpgsql | pg_proc/17995/0 | pg_language/13619/0 | n | language plpgsql |
| 57 | 17995 | `private.valid_tm_record_data(_s text, _d jsonb)` | plpgsql | pg_proc/17995/0 | pg_namespace/17636/0 | n | schema private |
| 58 | 19664 | `private.validate_home_attendance_fixture()` | plpgsql | pg_proc/19664/0 | pg_language/13619/0 | n | language plpgsql |
| 58 | 19664 | `private.validate_home_attendance_fixture()` | plpgsql | pg_proc/19664/0 | pg_namespace/17636/0 | n | schema private |
| 59 | 17767 | `public.admin_assign_club_role(_target_user_id uuid, _new_role text, _reason text)` | plpgsql | pg_proc/17767/0 | pg_language/13619/0 | n | language plpgsql |
| 59 | 17767 | `public.admin_assign_club_role(_target_user_id uuid, _new_role text, _reason text)` | plpgsql | pg_proc/17767/0 | pg_namespace/2200/0 | n | schema public |
| 60 | 17768 | `public.admin_get_audit_events(_limit integer)` | plpgsql | pg_proc/17768/0 | pg_language/13619/0 | n | language plpgsql |
| 60 | 17768 | `public.admin_get_audit_events(_limit integer)` | plpgsql | pg_proc/17768/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All captured edges have dependency type `n` (normal).
- This page records only catalog-tracked schema and language dependencies. It returned no relation, other routine, type, or extension dependency edges for these 20 routines in this `pg_depend` slice.
- Absence of a `pg_depend` edge is not proof of no semantic reference. PL/pgSQL bodies and dynamic SQL may refer to objects without catalog dependency edges.
- This is a bounded page only. Continue the inventory with ordinals 61–80 and reconcile source definitions and the protected PostgreSQL 17.11 schema-only export separately.
- Read-only catalog evidence; no production writes, grants, revokes, or candidate migrations.
