# KP2 recovery-to-production-baseline reconciliation — 2026-12-19

## Decision

**Synthetic KP2 recovery acceptance: PASS. Production baseline and release acceptance: BLOCKED.**

This document reconciles the successful custom-DDL independent-cluster evidence with the separately protected production-derived evidence. It does not authorize a production export, migration, grant, replay, deployment, or merge.

- Repository: `jacqmurithi-ux/kreative-pod`
- PR #15: Draft, open, unmerged
- Reviewed head: `92e68e003f3dda88fa5c10dd4d17a4c882bbcf64`
- Production Supabase project: `owvvimydkjsjlrmnzvdi`
- Production PostgreSQL: 17.11 (`server_version_num=170011`)

## 1. Recovery evidence — closed

The following synthetic recovery requirements are satisfied and must not be reopened without a new regression:

| Requirement | Evidence | Result |
|---|---|---|
| KP2-generated DDL is actually executed, not merely planned | Independent-cluster run #782, artifact `17283496251`; generated inventory SQL executed against the independent target | PASS |
| Two independent PostgreSQL 17.11 clusters | Run #782 source and target logs/version checks | PASS |
| Full canonical source/target reconciliation | 357 source records, 357 target records; zero canonical source-only and target-only records; 141 dependency records each | PASS |
| Ownership, object ACLs, grantors, role attributes/memberships and default ACLs | Canonical reconciliation plus component evidence/manifests | PASS |
| Extensions, extension members, event triggers, partitions and dependency ordering | Executed restore plus source/target catalog reconciliation | PASS |
| Fail-closed unsupported-family handling and negative tests | Positive/negative renderer workflow #500 and independent rehearsal | PASS |
| Evidence integrity | 30-entry SHA-256 manifest and component manifests verified; canonical inventory digest `b6437c4206dde0619e8fbce241471692081e995ba1e364b9cdfd1c56c471de49` | PASS |

The latest successful independent-cluster workflow is [run #782](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50424905449). Its evidence artifact is [`kp2-independent-cluster-evidence`](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50424905449). The companion positive/negative DDL workflow is [run #500](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50424905458).

Historical failures are retained, not erased:
- [Run #715](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50420741820) failed in the event-trigger/extension rehearsal because the target did not have `extensions.digest(bytea,text)`. The later successful rehearsal installs/verifies the extension prerequisite and completes the restore.
- [Run #381](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50420707694) captured deterministic PostgreSQL 17.11 snapshots (1,376 records, identical snapshot digest) but failed in subsequent catalog-fixture validation. It is superseded by later successful fixture and recovery runs.

The 357-record synthetic acceptance inventory is not the historical 330-record baseline and is not production-derived. Neither synthetic inventory may be relabelled as the live Supabase catalog.

## 2. Production-derived evidence — useful but incomplete

The repository contains read-only production catalog evidence from 2026-12-15 through 2026-12-19, including:
- PostgreSQL 17.11 identity/version observations.
- Role and membership evidence (including grantor, ADMIN, INHERIT and SET options).
- A 26-row default-ACL capture.
- Installed-extension inventory: seven installed extensions and 114 directly extension-owned dependency records, with bounded object-name pages.
- Function definition/metadata pages for public and private schemas; the private-function inventory count is 58 and public-function count is 108.
- A complete 58-row private-function effective EXECUTE matrix for the named roles.
- Public-function effective EXECUTE aggregate counts: 108 total, anon 6, authenticated 99, service_role 108, postgres 108.
- Production relation/column/constraint/trigger/policy evidence captured in earlier batches.

These records are valuable source evidence, but they are not one canonical, machine-readable, independently hashed production baseline. Some function pages retain curated text rather than byte-preserving full definitions; the public effective EXECUTE evidence is aggregate-only, not a complete 108-row identity/ACL matrix. The extension-owned list is direct extension membership, not the full transitive marketplace dependency closure. The dependency probe is explicitly incomplete; only bounded root-specific results such as `public.kp_categories` have been retained.

## 3. Hard production identity blocker — still open

The 2026-12-19 production session/privilege evidence records:

- The available Supabase SQL connector authenticated as `postgres` for both `current_user` and `session_user`.
- The connector does not expose an independent database-login selector.
- `SET ROLE supabase_read_only_user` failed with SQLSTATE `42501`.
- `supabase_read_only_user` is not an acceptable substitute: it has `BYPASSRLS=true`, inherits `pg_read_all_data` and `pg_monitor`, and has effective write privileges on relations and a sequence.
- No role changes, grants/revokes, production DDL/DML, migrations, exports or replays were performed.

Therefore the production extraction identity is **not certified**. Do not weaken the checks, reuse the unsuitable role, grant new privileges, or claim that a read-only connector session was established.

## 4. KP2-only protected capture and isolated restore — implemented; production dispatch pending

On PR branch `feat/catalog-schema-exporter-fixture`, commit `ad09ecb58024ef1b1d98af992b32243bc1bd9dc6`, the protected job has been replaced with a KP2-only path. It no longer calls `pg_dump` or `pg_restore`.

The protected job now:
- Uses `scripts/kp2_catalog_snapshot.py` against the configured source credential and writes deterministic JSONL only after all preflight checks pass.
- Requires exact PostgreSQL 17.11 (`server_version_num=170011`), a direct LOGIN identity, no privileged role attributes, no direct or inherited role memberships, no `pg_read_all_data`/`pg_write_all_data`, no effective table/sequence write privileges, no table REFERENCES/TRIGGER/MAINTAIN privileges, and no schema/database CREATE privileges. Catalog reads run in a read-only transaction; stale/partial output is removed and the final JSONL is atomically replaced.
- Sends the source JSONL through `scripts/kp2_catalog_ddl.py`. A renderer refusal is retained as evidence and prevents any restore attempt.
- Executes only KP2-generated SQL against a disposable, digest-pinned Supabase PostgreSQL 17.11 container.
- Reuses the captured source login identity only inside the isolated target for target recapture; its target-only password is not written to the source or artifact.
- Recaptures the target with the same KP2 snapshotter and compares complete canonical JSONL records with `scripts/compare_kp2_snapshots.py`. Only the current database name and role-setting array serialization are normalized; other captured fields remain exact.
- Uploads restricted source/renderer/restore/reconciliation evidence and SHA-256 manifests, including a checksum of the manifest itself. No production DDL, DML, grants, revokes, role changes, or schema changes are performed.

The synthetic GitHub Actions checks on the current head passed:
- Protected workflow PR run #50445845984: overall success; the protected `schema-export-restore` job was correctly skipped for a pull-request event; strict identity fixture and catalog fixture passed. Artifact ID `17292468493`.
- Independent-cluster run #50445845993: success; 357 source and 357 target records; full canonical comparison passed; SHA-256 `b6437c4206dde0619e8fbce241471692081e995ba1e364b9cdfd1c56c471de49`. Artifact ID `17292706403`.
- Positive/negative DDL round-trip run #50445845970: success. Artifact ID `17291688784`.

The identity negative tests specifically rejected inherited role membership, schema CREATE, table TRIGGER, table MAINTAIN, and database CREATE privileges; the clean PostgreSQL 17.11 fixture snapshot passed. The test output and its checksum are included in the fixture artifact.

**Production capture has not yet been dispatched.** A green PR workflow does not execute the protected job. The manual workflow dispatch must select branch `feat/catalog-schema-exporter-fixture` and explicitly set both `confirm_read_only_source=true` and `run_restore=true` (both default to false). The configured `KP_SCHEMA_READONLY_DATABASE_URL` secret is used without exposing its value. If the source identity fails any check, stop; do not grant privileges or weaken the guard.

No production source JSONL, production renderer output, production restore, production source/target diff, or production-derived SHA-256 manifest exists yet. Production baseline certification therefore remains BLOCKED and production replay remains NO-GO.

## 5. Remaining release requirements

| Release requirement | Current state | Closure evidence required |
|---|---|---|
| Independently authenticated least-privilege production extraction identity | BLOCKED | Direct connection as a dedicated identity; prove non-superuser, no CREATEDB/CREATEROLE/REPLICATION/BYPASSRLS, no inherited write-capable roles, and no effective writes; preserve exact role/membership/grantor evidence |
| Complete raw production baseline | OPEN | Authorized PostgreSQL 17.11 client-side capture of the exact live source catalog, all required object families, definitions, owners, ACLs, grantors, role state, extension state and dependencies; immutable raw artifacts |
| Full production function coverage | OPEN | Reconstructable exact source for all 108 public and 58 private functions, plus complete per-function effective EXECUTE matrix and default-ACL/membership reconciliation |
| Full marketplace dependency closure | OPEN | Bounded, paginated incoming/outgoing dependencies for every actual marketplace root, qualified identities across all catalog classes, counts and truncation checks |
| Extension prerequisite/ownership reconciliation against production | OPEN | Exact installed versions, schemas, owners, all extension members, target availability, and marketplace-to-extension dependency closure |
| Production object-family and namespace reconciliation | OPEN | Resolve live names/owners/columns and all existing schema conflicts against the raw source; do not infer columns or replace existing relations |
| Production-to-candidate delta | NOT STARTED | Canonical source baseline versus candidate target diff; every create/alter/grant/drop classified and reviewed; no broad `CREATE TABLE IF NOT EXISTS` masking |
| Production-target replay/rollback and integration acceptance | NOT STARTED | Only after the source baseline and delta are approved; independent restore first, then explicit production authorization |
| Evidence provenance and integrity | PARTIAL | SHA-256 manifest over the complete raw production source, generated DDL, logs, canonical source/target catalogs and diffs; independent checksum verification |

Known live-schema conflict checks remain mandatory: `private.kp_marketplace_admins` versus any candidate public-table assumption; `kp_variant_inventory` versus any proposed `kp_inventory`; and whether `kp_products.currency` exists. The live catalog must decide these; candidate assumptions must not.

## 6. Next safe execution sequence

1. Preserve the successful synthetic recovery evidence and manifests unchanged.
2. Manually dispatch the protected workflow from branch `feat/catalog-schema-exporter-fixture`, explicitly confirming the read-only source credential and isolated restore. Do not paste the secret into chat.
3. Inspect the actual production-derived artifact: source identity/version preflight, complete JSONL, KP2 renderer output or refusal, isolated target restore log, target JSONL, full canonical reconciliation, and every SHA-256 check. A renderer refusal is a valid fail-closed stop, not a successful restore.
4. If capture and isolated restore pass, reconcile the raw production baseline against the existing 2026-12-15–19 evidence, recording which older notes are confirmed, superseded, incomplete or conflicting.
5. Complete exact public/private function source and effective EXECUTE coverage, full marketplace dependency closure, extension ownership/version/member reconciliation, and live object/namespace reconciliation.
6. Only then produce the production-specific candidate delta and a reviewed rollback/replay plan. Production replay still requires a separate explicit authorization.

## Safety decision

- Synthetic KP2 custom-DDL recovery: **PASS**.
- Production baseline extraction: **BLOCKED**.
- Production release/replay: **NO-GO**.
- PR #15: **Draft, open, unmerged**.
- Production Supabase and Timau Union FC shop/checkout/payments/payouts: **untouched**.

No production SQL, grants, migrations, candidate replay, admin provisioning or deployment is authorized by this evidence reconciliation.
