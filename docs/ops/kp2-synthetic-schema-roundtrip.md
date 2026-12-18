# KP2 synthetic schema round-trip

**Purpose:** exercise PostgreSQL 17.11 custom-format schema export, isolated restore, catalogue comparison and checksums without a production credential.

## Workflow

- Workflow: `.github/workflows/kp2-synthetic-schema-roundtrip.yml`
- Fixture: `tests/fixtures/kp2-schema-roundtrip.sql`
- Runtime: disposable `postgres:17.11` Docker container on a GitHub-hosted runner.
- Trigger: push to `rebuild/kreative-pod-v2` when the workflow or fixture changes, or manual dispatch.
- Credentials: none; the fixture is scanned for connection strings and secret-like settings before execution.
- Databases: two temporary databases in the same disposable container, one source and one restore target.
- Evidence: custom dumps, archive TOCs, source/restored catalogue inventories, checksums and a result summary; artifact retention is seven days.

The fixture exercises a schema, identity-backed table, constraints, indexes, view, SQL and PL/pgSQL functions, trigger, RLS policy and role grants. The fixture role is created once in the disposable PostgreSQL cluster before export and restore because PostgreSQL roles are cluster-global and are not included in a schema-only `pg_dump`.

## Acceptance checks

1. Fixture contains no live connection material.
2. PostgreSQL 17.11 starts and both temporary databases are created.
3. The source fixture applies successfully.
4. `pg_dump --schema-only` produces a custom archive.
5. `pg_restore --exit-on-error` restores into the isolated target.
6. The source and restored catalog inventories match, including RLS, policy and reader privilege checks.
7. SHA-256 checksums validate and evidence is uploaded.

## Scope boundary

A pass proves only that this synthetic fixture round-trips on the pinned generic PostgreSQL image. It does **not** validate production credentials, source catalogue visibility, Supabase-managed schemas/extensions, production roles/memberships/ACLs, the production baseline, or recovery completeness. It is not a substitute for the manual credential-protected workflow in `kp2-schema-export-restore.yml`.

No production or Union test connection is configured or used. No live schema migration, rollback, reapplication, checkout, Paystack or payout operation is performed. PR #10 remains Draft.

## Executed evidence — 2026-12-18

The completed run is [GitHub Actions run 50293292063](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50293292063), commit `8d287d3fe0590d0c135e647204a6e36e8f78b96f`. The job conclusion is **success**; all setup, fixture, PostgreSQL startup, schema creation, export/restore, catalogue/TOC comparison, artifact upload and container cleanup steps completed successfully.

The artifact is `kp2-synthetic-schema-roundtrip-50293292063-1` (artifact ID `17225775960`), retained by GitHub until 2026-12-25. Its uploaded ZIP SHA-256 is:

`19fbec8ad3f63fa9895bfe856c9d956189960a15401a8c85c0b74e9b41e709cc`

The artifact contains source and restored custom dumps, raw and canonical archive TOCs, the inventory SQL, both catalogue inventories, `RUN-LOG.txt`, `RESULT.txt`, and `SHA256SUMS`. The downloaded artifact was independently extracted and all nine entries in `SHA256SUMS` verified successfully. Source/restored inventories and canonical TOC entries compare identically.

Observed source and restored catalogue inventory:

- 1 schema, 1 table, 1 identity sequence, 3 indexes, 2 constraints
- 1 view, 2 functions, 1 trigger, 1 RLS policy
- RLS enabled; reader has schema USAGE and table SELECT

The generic image digest recorded in the run log is `postgres@sha256:ff87138949ad9a46f32ff23bd6852b52ce024a13dffe9b4087be98292cdd3b4f`. Server, `pg_dump`, and `pg_restore` each reported PostgreSQL 17.11.

Earlier failed attempts are retained as diagnostic history: run [50292811221](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50292811221) exposed duplicate creation of a cluster-global role; run [50292909556](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50292909556) exposed `pg_restore` using the container OS user's default database role. Both defects were fixed before the passing run.

This is reproducible synthetic PostgreSQL evidence only. It does not certify a production Supabase export, managed extension compatibility, project-global role/ACL recovery, Auth/Storage, secrets, external integrations, or complete production recovery. The separate credential-protected source export/restore gate remains outstanding.
