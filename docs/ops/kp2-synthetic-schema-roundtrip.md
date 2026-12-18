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
