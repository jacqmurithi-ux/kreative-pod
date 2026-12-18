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
