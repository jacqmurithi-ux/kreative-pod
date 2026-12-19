# Independent PostgreSQL 17.11 custom DDL restore rehearsal — 2026-12-19

## Result

<badge>PASS — synthetic custom-KP2 restore and complete fixture-catalog reconciliation across independent PostgreSQL 17.11 clusters.</badge>

This supersedes the earlier 290-record native-dump rehearsal documented in the previous version of this file. The latest run exercised the KP2 renderer and generated DDL; it did not use `pg_dump` or `pg_restore`.

- Repository: `jacqmurithi-ux/kreative-pod`
- Tested commit: `df6103d90274aed545fdca855c7212f2f7f34f78`
- PR #15: Draft, open, unmerged
- Independent-cluster push run #780: https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50424590389
- Independent-cluster PR run #779: https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50424584102
- Both runs: **success**
- Artifact: `kp2-independent-cluster-evidence` (artifact ID `17283286422`)
- Artifact ZIP SHA-256: `6060252cc0021aa65d1853795de20fa35cd837c5bf3e37e23ea7cd4fb20a4251`
- Overall evidence manifest: 30 entries, all present and hash-matching
- Overall manifest SHA-256: `0f79858b9ae10bc70427b798f20dcef7b359a1baec63326e80bbf9ae867a0164`
- Manifest self-hash file: `KP2-INDEPENDENT-SHA256SUMS.sha256`
- Role-membership, default-ACL and event-extension sub-manifests: all verified

Both clusters used PostgreSQL 17.11. The source and target were separate containers with independent data directories and independent databases.

## Rehearsal sequence

1. Started independent source and target PostgreSQL 17.11 clusters.
2. Created the synthetic inventory in the source cluster.
3. Rendered role and grantor-aware membership DDL; applied it to the independent target and reconciled the exact membership records.
4. Rendered and applied structured default-ACL DDL; reconciled source and target records.
5. Rendered and applied extension/event-trigger DDL on independent clusters, including the injected-failure rollback test.
6. Captured the source catalog with the guarded KP2 snapshotter.
7. Generated the inventory restore SQL with `scripts/kp2_catalog_ddl.py`.
8. Applied that generated SQL to the independent target using `psql` with error-stop enabled.
9. Recaptured the target catalog independently.
10. Compared the complete canonical source and target inventories and verified the evidence manifests.

The workflow contains no `pg_dump` or `pg_restore` invocation. The restored inventory was produced by KP2-generated DDL.

## Complete catalog reconciliation

- Source records: **357**
- Target records: **357**
- Source dependencies: **141**
- Target dependencies: **141**
- Canonical source-only records: **0**
- Canonical target-only records: **0**
- Canonical inventory SHA-256: `b6437c4206dde0619e8fbce241471692081e995ba1e364b9cdfd1c56c471de49`
- Full catalog equality: **PASS**

The source and target raw JSONL file hashes differ because the test databases have different names and PostgreSQL serializes some role GUC text-array values differently. The test normalizes only those representation differences; it does not normalize ownership, ACLs, grantors, role attributes, memberships, dependency identities or object definitions. I independently recomputed the canonical digest from the downloaded source artifact and confirmed it matches the stored digest. The canonicalized record multisets have zero differences.

Catalog record counts:

| Catalog kind | Records |
|---|---:|
| dependency | 141 |
| routine | 39 |
| role | 36 |
| column | 33 |
| privilege | 26 |
| role_membership | 23 |
| comment | 16 |
| relation | 8 |
| parameter_acl | 6 |
| constraint | 5 |
| index | 4 |
| type | 4 |
| schema | 3 |
| access_method | 2 |
| extension | 2 |
| sequence | 2 |
| database_acl | 1 |
| default_acl | 1 |
| event_trigger | 1 |
| event_trigger_inventory | 1 |
| policy | 1 |
| snapshot_manifest | 1 |
| trigger | 1 |

The reconciliation also explicitly checks ownership, ACLs, grantors, memberships, default ACLs, extensions, event triggers, partitions and dependency records.

## Renderer execution-order defects resolved by this rehearsal

The actual SQL and execution logs exposed and drove fixes for these issues:

- Extension-owned access-method checks now follow their provider extension, and ordinary dependents of extension members are ordered after `CREATE EXTENSION`.
- View and materialized-view rewrite dependencies are captured and scheduled against the owning relation's effective DDL rank.
- Table constraints and indexes are delayed until their owning table has been created.
- Enum, domain and composite-type labels are resolved to stable catalog identities before scheduling.
- Serial sequences are created before table defaults reference them; sequence ownership is applied after the table exists.
- Schema USAGE grants required by object owners are applied before dependent DDL.
- Column-default dependencies on functions and sequences are captured from `pg_attrdef`.
- Materialized views preserve their captured access method and strip a trailing definition terminator before the population clause.
- Partition creation pins the captured table access method for the partition statement, then resets the session setting.

The generated SQL was inspected for the inventory's key prerequisite order: extension/type/sequence/schema prerequisites before dependent tables; table before its constraints, indexes and views; and captured access method around partition creation.

## Artifact and log verification

The downloaded artifact contains the generated inventory SQL, renderer log, complete source and target JSONL captures, canonical digest, reconciliation output, and both cluster logs. The overall 30-entry SHA-256 manifest verifies every uploaded file other than the manifest and its separate self-hash file. The self-hash matches the actual manifest bytes.

All three component manifests also verify:

- Role membership: expected and actual canonical hashes match; grantor precondition evidence is present.
- Default ACL: expected, source actual and target actual hashes match.
- Event/extension restore: source and target actual hashes match.

The cluster logs were inspected. They contain:
- A Supabase-image startup probe where the `pg_net` worker attempted to connect as the absent `postgres` role and exited during startup; both databases subsequently became ready and the workflow completed.
- The expected PgBouncer authentication warning from the image's auth function.
- The target-side `SELECT 1/0` error used deliberately to inject a failure into the event-trigger restore transaction. The rollback assertion passed and the target contained none of the partial extension/schema/event-trigger objects.

These log entries are recorded rather than silently discarded; none represents a failed inventory restore.

## Historical baseline preservation

The previously retained **330-record canonical baseline** remains a separate historical reference:

- Record count: **330**
- SHA-256: `0e76b64d5150455d31d8a21a4dd981273cd391c6cf263390233b8aa5b50a429b`

This rehearsal's 357-record/141-dependency inventory is an expanded synthetic acceptance fixture. It does **not** replace or relabel the 330-record baseline, and this run did not recompute that historical baseline.

## Scope and production boundary

This is a successful synthetic custom-DDL acceptance rehearsal. It is not a production restore or certification of the production Supabase catalog. No production credentials were used; no production extraction, migration, grant, schema change or replay was performed.

- PR #15 remains Draft, open and unmerged.
- Production Supabase remains untouched.
- The production recovery gate remains **NOT PASSED** until the separately controlled production baseline, production object-family coverage and production-specific ACL/ownership/dependency evidence are complete and independently reviewed.

The next acceptance action is to preserve this evidence on the PR and conduct a full review of the production-baseline coverage and release checklist before any production extraction or change.
