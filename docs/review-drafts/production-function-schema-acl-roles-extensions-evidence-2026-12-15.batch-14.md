# Production function and schema ACLs, role memberships, extensions — batch 14 (2026-12-15)

Read-only catalogue capture. Supabase project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.0.003.

## Function ACLs

All seven scoped marketplace functions are owned by postgres, SECURITY DEFINER, and have `search_path=""`.

| Function | Identity arguments | Explicit EXECUTE grants |
|---|---|---|
| private.kp_adjust_variant_inventory | p_variant_id uuid, p_delta integer, p_reason text | postgres, authenticated |
| private.kp_initialize_variant_inventory | none | postgres |
| private.kp_is_creator_member | p_creator_id uuid | postgres, authenticated |
| private.kp_is_marketplace_admin | none | postgres, authenticated |
| private.kp_review_creator_application | p_application_id uuid, p_decision text, p_creator_slug text, p_reviewer_note text | postgres, authenticated |
| private.kp_review_product | p_product_id uuid, p_decision text, p_note text | postgres, authenticated |
| private.kp_submit_product_for_review | p_product_id uuid | postgres, authenticated |

No grant option was returned for these EXECUTE grants. ACLs were expanded from explicit function ACLs or PostgreSQL function defaults.

## Schema ACLs

### private
- Owner: postgres.
- Explicit privileges: postgres CREATE, USAGE; authenticated USAGE; service_role USAGE.
- No anon grant.

### public
- Owner: pg_database_owner.
- Explicit privileges: PUBLIC USAGE; pg_database_owner CREATE and USAGE; postgres USAGE; anon USAGE; authenticated USAGE; service_role USAGE.
- No CREATE grants to application roles in this returned ACL.

## Role membership snapshot

The bounded role query captured memberships and role attributes for the application/service/admin roles and membership edges involving those roles.

- `anon`, `authenticated`, `service_role`, `pg_database_owner`: NOLOGIN, non-superuser; no direct membership rows returned for these roles.
- `authenticator`: LOGIN, NOINHERIT; member of anon, authenticated and service_role (admin_option false).
- `postgres`: LOGIN, INHERIT, CREATEROLE, CREATEDB, non-superuser; member of anon, authenticated, authenticator, pg_create_subscription, pg_monitor, pg_read_all_data, pg_signal_backend and service_role. Admin option true for those edges except supabase_privileged_role (admin option false).
- `supabase_admin`: LOGIN, superuser, CREATEROLE, CREATEDB.
- `supabase_auth_admin`: LOGIN, CREATEROLE, NOINHERIT.
- `supabase_realtime_admin`: NOLOGIN, NOINHERIT; member of anon, authenticated, service_role.
- `supabase_storage_admin`: LOGIN, CREATEROLE, NOINHERIT; member of authenticator.

This is a bounded role query, not a complete dump of every PostgreSQL role or every role-membership edge in the database. It does not include password/authentication secrets.

## Installed extensions

| Extension | Version | Schema | Owner |
|---|---|---|---|
| pg_cron | 1.6.4 | pg_catalog | supabase_admin |
| pg_net | 0.20.4 | extensions | supabase_admin |
| pg_stat_statements | 1.11 | extensions | postgres |
| pgcrypto | 1.3 | extensions | postgres |
| plpgsql | 1.0 | pg_catalog | supabase_admin |
| supabase_vault | 0.3.1 | vault | supabase_admin |
| uuid-ossp | 1.1 | extensions | postgres |

## Limitations
- Function and schema ACLs captured for scoped objects; full effective privilege checks across every privilege type and inherited role path remain outstanding.
- Default privileges were captured in prior batch 06 but creator/schema scope and completeness still require independent review.
- This batch does not establish a complete role catalogue or complete object dependency manifest.
- No sequence objects matching the scoped marketplace naming/ownership query were found earlier; broader sequence ownership and grants across referenced schemas still need review.

No production writes or candidate SQL changes were made.
