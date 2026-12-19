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

## 4. Production baseline export/reconciliation — not yet run

The current workflow `.github/workflows/kp2-schema-export-restore.yml` has a protected `schema-export-restore` job requiring explicit manual-dispatch inputs and the protected `KP_SCHEMA_READONLY_DATABASE_URL` secret. On PR-triggered run #411, the synthetic `catalog-fixture` job passed, but `schema-export-restore` was skipped because the run was a pull-request event and the explicit manual-dispatch confirmation inputs were absent.

The workflow's protected job currently uses `pg_dump --schema-only` / `pg_restore` for its baseline rehearsal. It is not evidence that the production KP2 snapshotter and custom DDL renderer have been run against production. The successful KP2-generated-DDL independent-cluster test is a separate synthetic acceptance gate.

No production source artifact, source/target production catalog diff, or production-derived SHA-256 manifest is attached to run #411. Do not infer otherwise from its green overall status.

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

1. Preserve the successful synthetic recovery evidence and its manifests unchanged.
2. Resolve the production identity gate without changing production grants or role attributes. Use an independently authenticated, already-authorized read-only credential; otherwise stop and request the appropriate authorized credential/session.
3. Once that identity is proven, capture the complete production baseline as immutable machine-readable evidence. The current connector-as-postgres notes are not a substitute.
4. Reconcile the raw production baseline against the existing 2026-12-15–19 evidence, explicitly recording which older notes are confirmed, superseded, incomplete or conflicting.
5. Produce a production-specific coverage matrix and canonical source manifest; only then compute the candidate delta and prepare a reviewed rollback/replay plan.

## Safety decision

- Synthetic KP2 custom-DDL recovery: **PASS**.
- Production baseline extraction: **BLOCKED**.
- Production release/replay: **NO-GO**.
- PR #15: **Draft, open, unmerged**.
- Production Supabase and Timau Union FC shop/checkout/payments/payouts: **untouched**.

No production SQL, grants, migrations, candidate replay, admin provisioning or deployment is authorized by this evidence reconciliation.
