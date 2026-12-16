# Expanded role graph, default privileges and dependency evidence — batch 15

Read-only PostgreSQL catalogue queries against project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.0.003. No production writes.

## Role graph

Captured all non-`pg_*` roles and their direct membership edges, including PostgreSQL 17 membership options (ADMIN, INHERIT, SET).

- `authenticator` is LOGIN, NOINHERIT, and is a member of anon, authenticated and service_role with SET allowed, INHERIT false, ADMIN false.
- `postgres` is LOGIN, INHERIT, CREATEROLE, CREATEDB; it is a member of anon, authenticated, authenticator, pg_create_subscription, pg_monitor, pg_read_all_data, pg_signal_backend and service_role with ADMIN/INHERIT/SET true; membership in supabase_privileged_role has ADMIN false, INHERIT/SET true.
- `supabase_etl_admin` and `supabase_read_only_user` inherit pg_monitor and pg_read_all_data; both also inherit supabase_privileged_role (ETL only).
- `supabase_realtime_admin` has SET membership in anon, authenticated and service_role, with INHERIT/ADMIN false.
- `supabase_storage_admin` has SET membership in authenticator, with INHERIT/ADMIN false.
- `anon`, `authenticated`, `service_role` and `pg_database_owner` have no direct membership edges in this result.
- Other non-system roles returned: dashboard_user, pgbouncer, supabase_admin, supabase_auth_admin, supabase_functions_admin, supabase_privileged_role, supabase_replication_admin.

This query enumerated non-`pg_*` roles and their direct memberships. It is not a proof of every transitive effective privilege and does not include PostgreSQL predefined roles beginning `pg_`.

## Default privileges

The captured pg_default_acl rows are owned by postgres or supabase_admin, scoped to schema public:
- postgres: functions default EXECUTE to postgres, anon, authenticated, service_role.
- postgres: sequences default SELECT, UPDATE, USAGE to postgres, anon, authenticated, service_role.
- postgres: tables default DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE to postgres, anon, authenticated, service_role.
- supabase_admin: matching public functions, sequences and tables defaults to postgres, anon, authenticated, service_role.

No default ACL row for private was returned by this query. The unusually broad public table/sequence defaults must be reviewed against existing project-wide conventions before any migration is designed; do not infer they were introduced by this marketplace work. No changes were made.

## Dependency query

A bounded pg_depend query (maximum 300 rows) for dependents of the 11 scoped kp_* relations returned table TOAST relations and relation indexes, including:
- private.kp_inventory_events_variant_idx
- private.kp_marketplace_audit_entity_idx
- public.kp_creator_applications_review_idx
- public.kp_creator_members_user_idx
- public.kp_variant_combination_unique
- public.kp_variant_sku_unique
- public.kp_products_creator_idx
- public.kp_products_discovery_idx

The query was deliberately bounded and primarily reports relation/index dependencies. It is not a complete cross-catalog dependency manifest for functions, policies, triggers, views, types, extension objects or external application references.

## Sequence scope

A broader sequence inspection query was attempted but failed because `pg_get_serial_sequence(..., 'id')` was applied to a sequence whose owning table does not have an `id` column (`auth.refresh_tokens_id_seq`). Therefore this batch makes no claim that the database has no sequences. The earlier no-matching-marketplace-sequence result was only scoped to marketplace naming; complete sequence ownership, definitions and ACLs remain outstanding.

## Release implications

- Role graph capture is broader, but effective privileges still need explicit has_*_privilege checks for all relevant object types and role contexts.
- Default privileges are captured but require independent interpretation and creator/schema applicability review.
- Dependencies and sequence inventory remain incomplete.
- No sanitized full baseline, SHA-256 manifest or PG17.11 replay test has been produced.
- No candidate SQL changes or production writes were made.
