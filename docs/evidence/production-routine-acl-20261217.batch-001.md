# Production routine ACL evidence — batch 001 (ordinals 1–20)

- Capture date: 2026-12-17
- Project: `owvvimydkjsjlrmnzvdi`
- PostgreSQL: 17.11
- Query: read-only `pg_proc` / `pg_namespace` inventory, ordered by schema, routine name, identity arguments, OID; page 1–20.
- Captured: raw `proacl`, whether NULL invokes built-in default ACL, expanded ACL entries with grantor/grantee/privilege/grantability, schema USAGE, and effective EXECUTE for anon/authenticated/service_role/postgres.
- No production writes, grants, revokes, or candidate migrations.

| Ordinal | Routine | Raw ACL | Built-in default? | anon EXECUTE | authenticated EXECUTE | service_role EXECUTE |
|---:|---|---|---|---:|---:|---:|
| 1 | `private.blog_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 2 | `private.blog_set_updated_at()` | `{postgres=X/postgres}` | No | No | No | No |
| 3 | `private.can_access_sponsor_agreement(uuid)` | `{postgres=X/postgres}` | No | No | No | No |
| 4 | `private.can_access_sponsor_agreement_object(text,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 5 | `private.can_access_sponsor_mockup(text,text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 6 | `private.can_access_sponsor_workspace(text)` | `{postgres=X/postgres}` | No | No | No | No |
| 7 | `private.can_manage_club_record(text[],boolean,uuid)` | `{postgres=X/postgres}` | No | No | No | No |
| 8 | `private.current_club_roles()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 9 | `private.current_sponsor_record_id()` | `{postgres=X/postgres}` | No | No | No | No |
| 10 | `private.enforce_homepage_hero_active_limit()` | `{postgres=X/postgres}` | No | No | No | No |
| 11 | `private.guard_attendance_fixture_update()` | `{postgres=X/postgres}` | No | No | No | No |
| 12 | `private.is_active_platform_admin(uuid)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 13 | `private.kit_can_manage()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 14 | `private.kit_can_read()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 15 | `private.kit_guard_first_aid_update()` | NULL | Yes | Yes* | Yes | Yes |
| 16 | `private.kit_guard_insert()` | NULL | Yes | Yes* | Yes | Yes |
| 17 | `private.kit_guard_item_update()` | NULL | Yes | Yes* | Yes | Yes |
| 18 | `private.kit_guard_movement()` | NULL | Yes | Yes* | Yes | Yes |
| 19 | `private.kit_is_coach()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |
| 20 | `private.kit_is_writer()` | `{postgres=X/postgres,authenticated=X/postgres}` | No | No | Yes | No |

`X` is EXECUTE. All expanded entries in this page were non-grantable and granted by `postgres`; every routine owner was `postgres`. PostgreSQL effective EXECUTE for `postgres` was true for all 20.

`* `anon` has effective EXECUTE through PUBLIC on these four NULL-ACL routines, but the `private` schema has no USAGE for anon. Effective routine privilege must not be confused with schema-qualified reachability. For all rows, `private` schema USAGE was false for anon and true for authenticated and service_role.

## Interpretation and limits

- A NULL `proacl` is not “no grants”: `acldefault('f', proowner)` expands the built-in function default, including PUBLIC EXECUTE here.
- Explicit raw ACLs above are preserved separately from effective `has_function_privilege` results.
- Effective privilege includes membership/inheritance effects; role-membership closure and grant paths remain a separate reconciliation.
- This page covers only ordinals 1–20. It is not a full ACL/default ACL reconciliation and makes no release-readiness claim.
