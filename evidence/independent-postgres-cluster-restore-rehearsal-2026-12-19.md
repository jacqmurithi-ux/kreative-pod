# Independent PostgreSQL 17.11 cluster restore rehearsal — 2026-12-19

## Result

**PASS — independent-cluster synthetic catalog capture and reconciliation. This is not production recovery certification and does not prove the custom DDL renderer can reconstruct the complete inventory.**

- Repository: `jacqmurithi-ux/kreative-pod`
- Tested commit: `504b51b273aef176f0180ec0763fd72e871878ee`
- PR #15: Draft, open, unmerged
- Workflow: [Run #50395183648](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50394923552)
- PostgreSQL image: `supabase/postgres@sha256:811d24b35354f7ec9384db1042ff33c33dd51e4ce9af79496c6d6ceef4029a6f`
- Both independent clusters reported PostgreSQL `170011` (17.11).
- Artifact: `kp2-independent-cluster-evidence` (artifact ID `17270945226`)
- Artifact SHA-256: `d4c286f6957052dcfdb8ef4a6c65692d421220469fadaf844106e3da914c1a08`

## Rehearsal sequence

1. Started two independent Supabase PostgreSQL 17.11 containers with separate data directories and database clusters.
2. Created the synthetic source fixture in the source cluster only.
3. Exported cluster-role DDL using `pg_dumpall --roles-only --no-role-passwords`, filtered to the synthetic `kp_inventory_*` roles so pre-existing Supabase system roles were not recreated on the target.
4. Applied those synthetic role and membership statements to the target cluster.
5. Created the target database independently.
6. Exported the source schema using native `pg_dump --schema-only --format=custom`.
7. Restored it into the target cluster using `pg_restore --exit-on-error`.
8. Refreshed the target materialized view and granted the synthetic snapshot login CONNECT on the target database as test-harness setup.
9. Captured source and target catalogs independently using the guarded snapshotter.
10. Compared canonical inventories and verified the SHA-256 manifest.

No production credentials or production database were used.

## Reconciliation result

- Source catalog records: **290**
- Target catalog records: **290**
- Canonical source/target inventory equality: **PASS**
- Canonical inventory SHA-256: `32e0e87507f9042984ae1ac60b08de0bfd889890ebe4c27c3750a95aa6613c83`
- SHA-256 manifest verification: **PASS** (all five listed evidence files verified)

The 290 records cover 18 catalog kinds:

| Catalog kind | Records |
|---|---:|
| dependency | 126 |
| routine | 38 |
| column | 33 |
| role_membership | 23 |
| privilege | 20 |
| role | 18 |
| relation | 8 |
| constraint | 5 |
| index | 4 |
| schema | 3 |
| type | 3 |
| extension | 2 |
| sequence | 2 |
| database_acl | 1 |
| default_acl | 1 |
| event_trigger | 1 |
| policy | 1 |
| trigger | 1 |

The fixture specifically retained the delegated membership chain: `supabase_admin` granted the reader role to the fixture owner with ADMIN OPTION, and the non-superuser fixture owner granted that role to the fixture member with explicit INHERIT and SET options. The source and target inventories preserved those grantor and option fields.

The extension inventory includes `pgcrypto` version `1.3` in the `extensions` schema and its extension dependency records. The schema restore also recreated the extension in the target cluster.

## Important scope qualifications

This was a native PostgreSQL `pg_dumpall`/ `pg_dump`/ `pg_restore` rehearsal across independent clusters. It verifies that the synthetic roles, membership metadata, schema objects, extension and catalog inventory can be transferred and reconciled in the two-cluster environment. **It does not demonstrate that the custom KP2 DDL renderer can yet generate this complete restore.** The full-inventory renderer continues to refuse unsupported records.

The target uses the same pinned Supabase image, so platform-predefined roles and extensions start from the same image baseline. Only synthetic `kp_inventory_*` role definitions and memberships are transferred from source; existing platform roles are not dropped or recreated.

The snapshot login's CONNECT privilege on the target database was explicitly granted by the test harness after database creation. Therefore this run compares database ACL metadata but does not prove that the custom exporter reconstructs every database ACL. The database-level ACL renderer remains a separate acceptance item.

The rehearsal is metadata-only. It does not restore customer/application rows, sequence runtime values, secrets, password verifiers or production data.

## Remaining engineering gates

- Implement custom DDL reconstruction for ownership, object grants and grantors, role attributes/memberships, default ACLs, database ACLs, extensions and all supported dependencies.
- Move database ACL creation into the restore plan and verify exact grantor semantics rather than relying on test-harness setup.
- Reconcile extension installation, schema, owner and member objects, including extension versions and dependencies.
- Add explicit tests for unsupported production families and fail-closed behavior.
- Rehearse the custom exporter—not only native PostgreSQL dump/restore—across two independent clusters.
- Complete a full production baseline only after the separate production identity gate is satisfied.

## Production boundary

- No production credentials used.
- No production extraction.
- No production schema changes, grants, migrations or replay.
- PR #15 remains Draft and unmerged.
- Overall production recovery gate remains **NOT PASSED**.
