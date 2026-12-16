# Production routine dependency evidence — batch 004 (routine ordinals 81–100)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Source: read-only `pg_depend` joined to `pg_proc`, `pg_namespace`, and `pg_language`.
- Ordering: schema, routine name, identity arguments, OID.
- Query returned 20 routines and 35 dependency edges: one schema-membership edge per routine plus language-membership edges for PL/pgSQL routines.
- Retained dependent/referenced catalog names, OIDs, subobject IDs, dependency type and object description.

| Ordinal | Routine OID | Exact routine identity | Language | Dependent catalog/OID/subid | Referenced catalog/OID/subid | Type | Description |
|---:|---:|---|---|---|---|:---:|---|
| 81 | 18623 | `public.homepage_hero_cron_authorized(_token text)` | sql | pg_proc/18623/0 | pg_namespace/2200/0 | n | schema public |
| 82 | 18520 | `public.homepage_hero_expire(_slide_id uuid)` | plpgsql | pg_proc/18520/0 | pg_language/13619/0 | n | language plpgsql |
| 82 | 18520 | `public.homepage_hero_expire(_slide_id uuid)` | plpgsql | pg_proc/18520/0 | pg_namespace/2200/0 | n | schema public |
| 83 | 18519 | `public.homepage_hero_expire_from_workspace(_slide_id uuid)` | plpgsql | pg_proc/18519/0 | pg_language/13619/0 | n | language plpgsql |
| 83 | 18519 | `public.homepage_hero_expire_from_workspace(_slide_id uuid)` | plpgsql | pg_proc/18519/0 | pg_namespace/2200/0 | n | schema public |
| 84 | 18518 | `public.homepage_hero_expired_paths()` | plpgsql | pg_proc/18518/0 | pg_language/13619/0 | n | language plpgsql |
| 84 | 18518 | `public.homepage_hero_expired_paths()` | plpgsql | pg_proc/18518/0 | pg_namespace/2200/0 | n | schema public |
| 85 | 18626 | `public.homepage_hero_is_current_user_platform_admin()` | sql | pg_proc/18626/0 | pg_namespace/2200/0 | n | schema public |
| 86 | 18517 | `public.homepage_hero_remove(_slide_id uuid)` | plpgsql | pg_proc/18517/0 | pg_language/13619/0 | n | language plpgsql |
| 86 | 18517 | `public.homepage_hero_remove(_slide_id uuid)` | plpgsql | pg_proc/18517/0 | pg_namespace/2200/0 | n | schema public |
| 87 | 18516 | `public.homepage_hero_save(_slide_id uuid, _image_path text, _caption text, _link_url text, _alt_text text, _ends_at timestamp with time zone, _order_index integer)` | plpgsql | pg_proc/18516/0 | pg_language/13619/0 | n | language plpgsql |
| 87 | 18516 | `public.homepage_hero_save(_slide_id uuid, _image_path text, _caption text, _link_url text, _alt_text text, _ends_at timestamp with time zone, _order_index integer)` | plpgsql | pg_proc/18516/0 | pg_namespace/2200/0 | n | schema public |
| 88 | 21123 | `public.install_report()` | plpgsql | pg_proc/21123/0 | pg_language/13619/0 | n | language plpgsql |
| 88 | 21123 | `public.install_report()` | plpgsql | pg_proc/21123/0 | pg_namespace/2200/0 | n | schema public |
| 89 | 20726 | `public.kit_get_fixtures()` | plpgsql | pg_proc/20726/0 | pg_language/13619/0 | n | language plpgsql |
| 89 | 20726 | `public.kit_get_fixtures()` | plpgsql | pg_proc/20726/0 | pg_namespace/2200/0 | n | schema public |
| 90 | 20727 | `public.kit_get_people()` | plpgsql | pg_proc/20727/0 | pg_language/13619/0 | n | language plpgsql |
| 90 | 20727 | `public.kit_get_people()` | plpgsql | pg_proc/20727/0 | pg_namespace/2200/0 | n | schema public |
| 91 | 20732 | `public.kit_record_movement(p_kit_item_id uuid, p_action text, p_quantity integer, p_from_person uuid, p_to_person uuid, p_fixture_id uuid, p_movement_date date, p_notes text)` | plpgsql | pg_proc/20732/0 | pg_language/13619/0 | n | language plpgsql |
| 91 | 20732 | `public.kit_record_movement(p_kit_item_id uuid, p_action text, p_quantity integer, p_from_person uuid, p_to_person uuid, p_fixture_id uuid, p_movement_date date, p_notes text)` | plpgsql | pg_proc/20732/0 | pg_namespace/2200/0 | n | schema public |
| 92 | 18445 | `public.media_can_manage()` | sql | pg_proc/18445/0 | pg_namespace/2200/0 | n | schema public |
| 93 | 19555 | `public.media_get_share_options(_table text, _record_id uuid)` | plpgsql | pg_proc/19555/0 | pg_language/13619/0 | n | language plpgsql |
| 93 | 19555 | `public.media_get_share_options(_table text, _record_id uuid)` | plpgsql | pg_proc/19555/0 | pg_namespace/2200/0 | n | schema public |
| 94 | 18454 | `public.media_get_workspace()` | plpgsql | pg_proc/18454/0 | pg_language/13619/0 | n | language plpgsql |
| 94 | 18454 | `public.media_get_workspace()` | plpgsql | pg_proc/18454/0 | pg_namespace/2200/0 | n | schema public |
| 95 | 18624 | `public.media_is_current_user_platform_admin()` | sql | pg_proc/18624/0 | pg_namespace/2200/0 | n | schema public |
| 96 | 18461 | `public.media_remove_fan_photo(_record_id uuid, _reason text)` | plpgsql | pg_proc/18461/0 | pg_language/13619/0 | n | language plpgsql |
| 96 | 18461 | `public.media_remove_fan_photo(_record_id uuid, _reason text)` | plpgsql | pg_proc/18461/0 | pg_namespace/2200/0 | n | schema public |
| 97 | 18460 | `public.media_reorder_fan_photos(_ids uuid[], _reason text)` | plpgsql | pg_proc/18460/0 | pg_language/13619/0 | n | language plpgsql |
| 97 | 18460 | `public.media_reorder_fan_photos(_ids uuid[], _reason text)` | plpgsql | pg_proc/18460/0 | pg_namespace/2200/0 | n | schema public |
| 98 | 18458 | `public.media_save_fan_photo(_record_id uuid, _image_path text, _caption text, _fixture_url text, _photo_date date, _alt_text text, _identifiable_children boolean, _reason text)` | plpgsql | pg_proc/18458/0 | pg_language/13619/0 | n | language plpgsql |
| 98 | 18458 | `public.media_save_fan_photo(_record_id uuid, _image_path text, _caption text, _fixture_url text, _photo_date date, _alt_text text, _identifiable_children boolean, _reason text)` | plpgsql | pg_proc/18458/0 | pg_namespace/2200/0 | n | schema public |
| 99 | 18455 | `public.media_save_social_post(_record_id uuid, _title text, _copy_text text, _channel text, _planned_for date, _post_url text, _status text, _reason text)` | plpgsql | pg_proc/18455/0 | pg_language/13619/0 | n | language plpgsql |
| 99 | 18455 | `public.media_save_social_post(_record_id uuid, _title text, _copy_text text, _channel text, _planned_for date, _post_url text, _status text, _reason text)` | plpgsql | pg_proc/18455/0 | pg_namespace/2200/0 | n | schema public |
| 100 | 18457 | `public.media_save_social_stats(_record_id uuid, _reach bigint, _impressions bigint, _likes bigint, _comments bigint, _shares bigint, _saves bigint, _link_clicks bigint, _followers_gained bigint, _posted_at date, _post_url text, _reason text)` | plpgsql | pg_proc/18457/0 | pg_language/13619/0 | n | language plpgsql |
| 100 | 18457 | `public.media_save_social_stats(_record_id uuid, _reach bigint, _impressions bigint, _likes bigint, _comments bigint, _shares bigint, _saves bigint, _link_clicks bigint, _followers_gained bigint, _posted_at date, _post_url text, _reason text)` | plpgsql | pg_proc/18457/0 | pg_namespace/2200/0 | n | schema public |

## Interpretation and limits

- All edges have dependency type `n` (normal).
- The page contains schema and procedural-language dependencies only. No relation, other routine, type, or extension dependency edges were returned in this `pg_depend` slice.
- Missing catalog edges do not prove missing semantic references. Function bodies, especially PL/pgSQL and dynamic SQL, require source-level reference analysis.
- Continue with ordinals 101–120 and reconcile with the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
