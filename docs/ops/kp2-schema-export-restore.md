# KP2 Supabase schema export and isolated recovery rehearsal

**Status:** workflow implementation committed for review; credential-protected execution and recovery evidence are still pending. PR #10 remains Draft.

## Safety contract

- Manual dispatch only. It does not run on pull-request events or pushes.
- Source credential is the repository Actions secret `KP_SCHEMA_READONLY_DATABASE_URL`. No connection string or credential is stored in Git or passed as a workflow input.
- The runner is pinned to `ubuntu-24.04` and installs PostgreSQL 17 client tools from the official PGDG apt repository. `psql`, `pg_dump`, and `pg_restore` are checked to be major version 17 before connecting. Source must report PostgreSQL 17.11 exactly. The source role must not be superuser, CREATEDB, CREATEROLE, replication-capable, or BYPASSRLS. Connections require TLS and set `default_transaction_read_only=on`.
- Every source connection requires TLS and sets `default_transaction_read_only=on`; source operations are catalogue reads and `pg_dump --schema-only`. No application DDL/DML is issued against the source.
- Restore target is a disposable Supabase PostgreSQL 17.11 OrioleDB-capable image pinned by immutable multi-platform digest `sha256:811d24b35354f7ec9384db1042ff33c33dd51e4ce9af79496c6d6ceef4029a6f`, bound to runner loopback. The ordinary PostgreSQL heap storage path remains the default; the OrioleDB extension is not enabled by this rehearsal unless present in the source extension inventory. The pulled image digest and server version are recorded. The workflow fails if the image is not PostgreSQL 17.11.
- Auth and Storage managed schemas are excluded from this application-schema dump. Auth users, sessions, Storage objects, database table data, project settings, secrets, and external integrations are not exported.
- Union test project, production application data, and the existing Timau Union FC shop are not targets. No checkout, Paystack, payout, migration, or production write is performed.
- Artifacts are restricted evidence and retained for seven days. Schema dumps may contain proprietary function definitions.

## Recovery checks implemented

1. Verify the protected source secret exists without printing it.
2. Assert exact PostgreSQL 17.11 and the source role's prohibited privilege attributes.
3. Capture source role attributes, role memberships, extension names/versions/schemas, and schema inventory.
4. Export the application schema in custom format while excluding Supabase-managed `auth` and `storage` schemas.
5. Start the digest-pinned Supabase PostgreSQL 17.11 image and record its immutable pulled digest.
6. Assert the target is PostgreSQL 17.11 and every source extension version is available in the target image.
7. Require every source non-system role to exist in the clean Supabase target. Missing roles stop the run; the workflow does not silently invent role mappings or replay privileged memberships.
8. Restore with owner changes disabled, then compare sorted object inventories for schemas, relations, functions, policies, triggers, and constraints.
9. Compare installed extension names, versions, and schemas; verify source checksums; produce restore checksums.
10. Upload logs, inventories, archive TOC, source dump, restore results, metadata, and checksums even on failure where evidence exists.

## Run procedure

1. A repository administrator must create `KP_SCHEMA_READONLY_DATABASE_URL` as an Actions secret. It must identify a dedicated least-privilege read-only database role—not a service-role, project owner, or superuser credential.
2. Confirm the role can read the required PostgreSQL catalogues and dump the intended application schemas. Do not broaden privileges merely to make the job pass without reviewing the exact grant.
3. Open Actions → **KP2 Supabase schema export and isolated recovery** → Run workflow.
4. Explicitly confirm the read-only source assertion and isolated restore input.
5. Inspect the complete job logs and download the restricted artifact. Never paste the connection URL into workflow inputs, issue comments, or logs.
6. Verify `SHA256SUMS`, `RESTORE-SHA256SUMS`, the object/extension diffs, source/target version evidence, and image digest. Preserve failed runs too; a failed restore is a compatibility finding, not a pass.

## Fail-closed behaviour and known limitations

- Missing secret, non-17.11 source, elevated source role, dump failure, unavailable extension version, missing source role, restore failure, object inventory difference, extension inventory difference, or checksum failure blocks the gate.
- Role attributes and memberships are exported as evidence, but not replayed. The clean Supabase image must already contain every source role; custom-role reconstruction and exact membership/ACL reconciliation remain separate work before this can be called a complete permission recovery.
- The source dump excludes Auth and Storage schemas and does not include their underlying users, sessions, or objects. Supabase's own `db dump` documentation similarly distinguishes the default schema dump from data and custom-role exports. See [Supabase CLI db dump](https://supabase.com/docs/reference/cli/supabase-config) and [platform backup scope](https://supabase.com/docs/guides/platform/backups).
- Supabase-managed schemas and extensions are version-sensitive. The official self-hosted Postgres image supplies Supabase-specific roles and extensions, but a generic image tag is not proof of parity with the managed production service. See [Supabase Postgres image](https://hub.docker.com/r/supabase/postgres) and [self-hosted Docker guidance](https://supabase.com/docs/guides/self-hosting/docker).
- The pinned Supabase image is an isolated compatibility target, not a full clone of Supabase's managed control plane. It does not recreate Auth service state, Storage objects, project configuration, secrets, network/cron integrations, or provider state.
- A successful run will prove only the defined application-schema recovery slice against that exact image digest. It will not certify complete production disaster recovery or authorize loading any migration into either existing project.

## Release boundary

No production writes, no Union test changes, no migration application, no rollback/reapplication, no checkout, no Paystack, and no payouts. PR #10 must remain open and Draft.
