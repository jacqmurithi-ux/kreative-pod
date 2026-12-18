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
