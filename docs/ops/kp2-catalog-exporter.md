# KP2 catalog extraction — fixture phase

## Status

This is an experimental, read-only catalog snapshotter for PostgreSQL 17.x. It is
not yet a production schema exporter, does not emit executable restore DDL, and
must not be used as release evidence. It is intentionally separate from the
existing pg_dump workflow.

## Why this exists

The production export role has no table SELECT grants. The previous
`pg_dump --schema-only` attempt tried to acquire ACCESS SHARE locks on
application relations and failed. This prototype reads PostgreSQL catalogs and
uses PostgreSQL's definition functions; it does not select application rows,
lock application tables, or read sequence values.

## Fixture coverage

`tests/catalog-export/fixture.sql` creates synthetic examples of:
- schemas, enum and domain types;
- identity and ordinary sequences;
- tables, columns, defaults, checks, primary/unique/foreign keys;
- indexes and a view;
- a PL/pgSQL function and trigger;
- enabled and forced RLS plus a policy;
- comments and grants;
- an extension.

The fixture contains no real user or business data.

## Run locally

Requires Python 3.11+, PostgreSQL 17.x, and psycopg 3:

```sh
python -m pip install 'psycopg[binary]>=3.2,<4'
psql "$FIXTURE_DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/catalog-export/fixture.sql
DATABASE_URL="$FIXTURE_DATABASE_URL" python scripts/kp2_catalog_snapshot.py --output /tmp/catalog.jsonl
sha256sum /tmp/catalog.jsonl
```

## Deliberate limitations

The JSONL output is a deterministic catalog evidence snapshot, not DDL. In
particular, it does not yet reconstruct executable CREATE statements, ACL
GRANT statements, role membership/password state, event triggers, publications,
subscriptions, foreign servers, user mappings, materialized-view refresh data,
or every PostgreSQL object class. Some dependency rows include cluster-local
OIDs and therefore require normalization before cross-database comparison.
The extension list is inventory only; extension-owned objects are not recreated.

The prototype must pass fixture validation, have OID-independent dependency
identifiers, and gain DDL generation plus restore-and-reconcile tests before
any production workflow can call it. Production credentials are not used by
this fixture workflow.


## Fail-closed DDL renderer (experimental)

`scripts/kp2_catalog_ddl.py` is a first dependency-phased renderer for a
restricted object set. It emits schemas, enum/domain types, standalone
sequences, ordinary tables, supported table constraints, indexes, views,
routines, RLS flags, policies and triggers in dependency phases. It consumes
the JSONL snapshot only; it does not connect to a database.

It refuses to write an output file when it encounters catalog kinds not yet
reconstructed, including role creation/membership, explicit ACLs, default
ACLs, database ACLs, extensions and event triggers. It also refuses
partitioned/foreign/materialized relations, generated columns and identity
sequence ownership cases. These are intentional hard stops, not objects to
skip. The current fixture includes several such cases, so its expected result
is a named refusal and no partial SQL file—not a successful export.

The renderer is not yet an accepted restoration exporter. It does not yet
preserve ownership, grants/grantors, role attributes, sequence ownership,
extension-owned objects, partitioning, materialized-view state, or every
dependency edge. The current workflow checks the refusal contract only.
Successful executable export, isolated restore, full reconciliation and
complete evidence manifests remain outstanding.


## Expanded role, ACL and sequence catalog evidence

The snapshot now emits non-system role attributes without password material,
OID-independent privilege records expanded through PostgreSQL `aclexplode`
(grantee, grantor, privilege and grant-option), explicit owners for enum/domain
types and sequences, and sequence ownership dependencies (owning table and
column, including dependency type). The fixture workflow asserts that role,
privilege and sequence-ownership records are present.

This is evidence capture, not yet faithful DDL reconstruction. The renderer
continues to fail closed on role, membership, privilege, default-ACL,
database-ACL and extension records. It must not infer that a target role exists,
recreate privileged Supabase service roles, or flatten grantor/grant-option
semantics. Sequence ownership is captured but not yet emitted as
`ALTER SEQUENCE ... OWNED BY`; identity-sequence reconstruction is still
blocked. Extension installation must verify target availability and exact
version before emitting `CREATE EXTENSION`. Object ownership changes must be
ordered after role availability and object creation.

Consequently this change improves the source evidence but does not make the
fixture a successful executable export or restore. The four-part recovery gate
remains NOT PASSED.


## 2026-12-19 engineering status — supersedes earlier prototype-only status above

The preceding sections describe the initial fixture phase and are historical. The current branch has since added structured role/membership, ownership, ACL/grantor, database/default ACL, extension, event-trigger, partition and dependency capture/rendering.

The current synthetic acceptance evidence is:
- Independent PostgreSQL 17.11 custom-KP2 DDL restore and complete canonical catalog reconciliation: PASS, 357 source and 357 target records, zero canonical differences.
- Ownership, ACLs, grantors, role attributes/memberships, default ACLs, extension/event-trigger/partition dependency coverage: exercised in the independent-cluster rehearsal.
- Positive and negative renderer tests: successful on the current reviewed head.
- Evidence manifests: verified for the referenced rehearsal artifacts.

See `evidence/independent-postgres-cluster-restore-rehearsal-2026-12-19.md` and `evidence/production-baseline-reconciliation-2026-12-19.md`.

**Boundary:** these are synthetic PostgreSQL 17.11 acceptance tests, not a production extraction or production recovery certification. The production session evidence still does not establish an independently authenticated least-privilege source identity. The current Supabase connector session is `postgres`; `supabase_read_only_user` is unsuitable because it has BYPASSRLS and effective write privileges. The protected production export/restore job was skipped on PR-triggered run #411 because its explicit manual-dispatch confirmation inputs were not supplied.

Accordingly:
- Synthetic custom-DDL recovery: PASS.
- Production baseline extraction and production-specific reconciliation: BLOCKED.
- Production replay/deployment: NO-GO.
- PR #15 must remain Draft and unmerged until the production baseline, complete dependency/function/ACL reconciliation, candidate delta, and release evidence are independently reviewed.

No production grants, role changes, schema changes, migrations, exports or replays are implied or authorized by the synthetic test results.


## 2026-12-19 protected KP2 capture workflow — current state

The older prototype notes above are historical. On branch `feat/catalog-schema-exporter-fixture`, the protected `schema-export-restore` job now uses only the KP2 snapshotter, fail-closed DDL renderer, an isolated PostgreSQL 17.11 target, a second KP2 snapshot, and full canonical reconciliation. It does not invoke `pg_dump` or `pg_restore`.

The source snapshotter enforces exact PostgreSQL 17.11 and a direct, non-privileged LOGIN identity. It rejects any role membership, `pg_read_all_data`/`pg_write_all_data`, effective table/sequence write privileges, table REFERENCES/TRIGGER/MAINTAIN, schema CREATE, and database CREATE. It performs catalog reads in a read-only transaction and atomically writes JSONL only after successful validation.

The protected job's restore path is:
1. Capture source JSONL through `kp2_catalog_snapshot.py`.
2. Render only through `kp2_catalog_ddl.py`; renderer refusal blocks restore and is uploaded as evidence.
3. Execute generated DDL only in a digest-pinned disposable Supabase PostgreSQL 17.11 container.
4. Recapture with the same snapshotter and compare the complete canonical inventory using `compare_kp2_snapshots.py`.
5. Verify and upload source, renderer, restore, reconciliation and SHA-256 evidence.

Latest synthetic checks on commit `ad09ecb58024ef1b1d98af992b32243bc1bd9dc6`:
- Run #50445845984 — strict extraction identity and catalog fixture PASS; artifact 17292468493. The protected production job was skipped because this was a PR event.
- Run #50445845993 — independent PostgreSQL 17.11 restore and full catalog comparison PASS; 357 source/target records; canonical SHA-256 `b6437c4206dde0619e8fbce241471692081e995ba1e364b9cdfd1c56c471de49`; artifact 17292706403.
- Run #50445845970 — positive/negative DDL round-trip PASS; artifact 17291688784.

The protected production workflow has **not** yet been manually dispatched. Both manual inputs default to false. Select `feat/catalog-schema-exporter-fixture` and explicitly confirm both the read-only source credential and isolated restore. Production remains untouched and production certification remains NO-GO until the production-derived artifact and all remaining marketplace/function/dependency/candidate-delta gates are reviewed.
