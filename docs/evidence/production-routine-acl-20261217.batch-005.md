# Production routine ACL evidence — batch 005 (ordinals 81–100)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only `pg_proc` / `pg_namespace` catalog query ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default marker, expanded grantor/grantee/privilege/grantability, schema USAGE and effective EXECUTE.
- Owner `postgres` for all rows. All explicit entries are non-grantable and granted by postgres. Effective EXECUTE for postgres is true for all rows.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 81 | `public.homepage_hero_cron_authorized(text)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 82 | `public.homepage_hero_expire(uuid)` | `{postgres=X/postgres,service_role=X/postgres}` | No | No | Yes |
| 83 | `public.homepage_hero_expire_from_workspace(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 84 | `public.homepage_hero_expired_paths()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 85 | `public.homepage_hero_is_current_user_platform_admin()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 86 | `public.homepage_hero_remove(uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 87 | `public.homepage_hero_save(uuid,text,text,text,text,timestamptz,integer)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 88 | `public.install_report()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 89 | `public.kit_get_fixtures()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 90 | `public.kit_get_people()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 91 | `public.kit_record_movement(uuid,text,integer,uuid,uuid,uuid,date,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 92 | `public.media_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 93 | `public.media_get_share_options(text,uuid)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 94 | `public.media_get_workspace()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 95 | `public.media_is_current_user_platform_admin()` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 96 | `public.media_remove_fan_photo(uuid,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 97 | `public.media_reorder_fan_photos(uuid[],text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 98 | `public.media_save_fan_photo(uuid,text,text,text,date,text,boolean,boolean,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 99 | `public.media_save_social_post(uuid,text,text,text,date,text,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 100 | `public.media_save_social_stats(uuid,bigint,bigint,bigint,bigint,bigint,bigint,bigint,bigint,date,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |

All rows have non-NULL `proacl`; no built-in default ACL expansion applies. Public schema USAGE is true for anon, authenticated and service_role across this page.

## Notes and limits

- `X` denotes EXECUTE.
- Ordinals 81–82 are service_role-only among the three API roles; ordinals 83–100 grant authenticated and service_role. None grants anon EXECUTE.
- Effective privilege includes membership/inheritance and is separate from direct ACL entries.
- This is a bounded page only; role membership paths, default ACL creator/role reconciliation and protected dump comparison remain open.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
