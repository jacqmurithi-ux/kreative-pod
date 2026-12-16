# Production routine ACL evidence — batch 003 (ordinals 41–60)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only `pg_proc` / `pg_namespace` query, ordered by schema, routine name, identity arguments, OID.
- Captured raw ACL, NULL/default marker, expanded ACL entries, schema USAGE and effective EXECUTE.
- All owners: `postgres`; all expanded ACL entries are non-grantable and granted by postgres.

| Ordinal | Routine | Raw ACL | anon EXEC | authenticated EXEC | service_role EXEC |
|---:|---|---|---:|---:|---:|
| 41 | `private.shop_set_estimated_fulfillment_dates()` | `{postgres=X/postgres}` | No | No | No |
| 42 | `private.shop_set_product_audit_fields()` | `{postgres=X/postgres}` | No | No | No |
| 43 | `private.shop_stock_movements_immutable()` | `{postgres=X/postgres}` | No | No | No |
| 44 | `private.sponsor_can_read_agreement_path(text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | Yes | No |
| 45 | `private.sponsor_can_read_tagged_media_path(text)` | `{postgres=X/postgres,authenticated=X/postgres}` | No | Yes | No |
| 46 | `private.sponsor_eval_can_manage()` | `{postgres=X/postgres}` | No | No | No |
| 47 | `private.sponsor_proposal_immutable_guard()` | `{postgres=X/postgres}` | No | No | No |
| 48 | `private.sponsor_proposal_version_guard()` | `{postgres=X/postgres}` | No | No | No |
| 49 | `private.sponsor_workspace_guard()` | `{postgres=X/postgres}` | No | No | No |
| 50 | `private.sync_public_sponsor(uuid)` | `{postgres=X/postgres}` | No | No | No |
| 51 | `private.sync_public_sponsor_from_record()` | `{postgres=X/postgres}` | No | No | No |
| 52 | `private.sync_public_sponsor_from_settings()` | `{postgres=X/postgres}` | No | No | No |
| 53 | `private.touch_updated_at()` | `{postgres=X/postgres}` | No | No | No |
| 54 | `private.user_has_active_club_role(uuid,text)` | `{postgres=X/postgres}` | No | No | No |
| 55 | `private.valid_club_record_data(text,jsonb)` | `{postgres=X/postgres}` | No | No | No |
| 56 | `private.valid_coach_record_data(text,jsonb)` | `{postgres=X/postgres}` | No | No | No |
| 57 | `private.valid_tm_record_data(text,jsonb)` | `{postgres=X/postgres}` | No | No | No |
| 58 | `private.validate_home_attendance_fixture()` | `{postgres=X/postgres}` | No | No | No |
| 59 | `public.admin_assign_club_role(uuid,text,text)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |
| 60 | `public.admin_get_audit_events(integer)` | `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` | No | Yes | Yes |

- All rows have `proacl IS NOT NULL`; no built-in default ACL expansion applies in this page.
- `private` schema USAGE: anon=false, authenticated=true, service_role=true for ordinals 41–58.
- `public` schema USAGE: anon=true, authenticated=true, service_role=true for ordinals 59–60.
- Effective EXECUTE for postgres is true for all 20 rows.

## Interpretation and limits

- `X` denotes EXECUTE. No expanded entry is grantable.
- Effective privilege includes role membership/inheritance and is recorded separately from direct ACL entries.
- This is a bounded page only; it does not complete all 166 routines, default ACL reconciliation, role membership closure or protected schema-dump reconciliation.
- Read-only evidence only; no production writes, grants, revokes or candidate migrations.
