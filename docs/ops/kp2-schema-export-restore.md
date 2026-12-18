# KP2 schema export and isolated restore rehearsal

**Status:** workflow added for review; not yet executed. PR #10 remains Draft.

## Safety contract

- This workflow is manual-only. It does not run on pull-request events or pushes.
- It uses the repository secret `KP_SCHEMA_READONLY_DATABASE_URL`; no database URL or credential is stored in Git.
- The source connection must use a dedicated database role that is not superuser, cannot create databases or roles, cannot replicate, and cannot bypass RLS.
- Export uses `pg_dump --schema-only`; it does not issue application DDL/DML or change production objects.
- Restore target is a disposable `postgres:17.11` container bound to loopback on the GitHub-hosted runner.
- No Union test project URL or credential is used. The existing Timau Union FC shop is not referenced.
- Artifact retention is one day. Schema dumps can contain proprietary function definitions and should be treated as restricted repository evidence.

## Run procedure

1. A repository administrator creates `KP_SCHEMA_READONLY_DATABASE_URL` as an Actions secret. It must identify a dedicated least-privilege read-only database role; do not use a service-role or owner credential.
2. Confirm network access is limited to the GitHub runner's approved route and that the role has sufficient catalogue visibility for the intended schema scope.
3. Open Actions → **KP2 schema export and isolated restore** → Run workflow.
4. Explicitly confirm the read-only source assertion and isolated restore input.
5. Inspect the job log and download the short-lived artifact. Never paste the connection URL into workflow inputs or logs.
6. Verify `SHA256SUMS`, `RESTORE-SHA256SUMS`, the archive TOC comparison and PostgreSQL version evidence before declaring a pass.

## Fail-closed behaviour

The job stops if the secret is missing, the source is not PostgreSQL 17.x, the connected role has elevated role attributes, the dump is empty, restore fails, or the restored archive TOC differs. A failed run is evidence of an unresolved compatibility or privilege issue, not a successful backup.

## Known coverage limitations — not a production baseline certification

This first workflow deliberately does **not** claim a complete Supabase recovery package:

- `pg_dump --schema-only` captures database object definitions visible to the connected role, but not table data, Auth users, Storage objects, project settings, secrets, cron/network service state, or external provider configuration.
- The role inventory is descriptive only; it does not export password hashes, role memberships, ownership, or a restorable global-role script.
- `--no-owner` avoids replaying production ownership on the isolated target. ACLs are retained by default, but restoration can fail if referenced roles or Supabase-managed schemas/extensions are absent.
- The generic PostgreSQL 17.11 image does not contain every Supabase-managed extension. An extension/managed-schema failure must remain a failed rehearsal; do not work around it by silently excluding objects.
- PostgreSQL 17.x is checked here. Exact minor/build and extension parity must be separately asserted before the export can serve as a production-baseline recovery artifact.

Therefore this is an automated export-and-restore **capability rehearsal**, not proof of a complete production schema backup or permission to import anything into the Union test or production projects. A full baseline still needs an approved Supabase-compatible restore image/environment, complete roles/ACL/dependency capture, exact extension parity, and independent object-level reconciliation.

## Release boundary

No production writes, no Union test changes, no migration application, no rollback, no reapplication, no checkout, no Paystack, and no payouts are performed by this workflow. PR #10 must remain open and Draft.
