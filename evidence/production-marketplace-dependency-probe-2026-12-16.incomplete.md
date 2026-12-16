# KREATIVE POD marketplace dependency probe — exploratory, incomplete — 2026-12-16

Project: production Supabase `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
Read-only catalogue query. This is explicitly NOT a complete dependency manifest.

## Query
```sql
with roots as (
 select c.oid,c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname in ('public','private') and c.relname like 'kp\_%' escape '\'
), deps as (
 select r.relname as root_relation,
 d.classid::regclass::text as dependent_catalog,
 d.objid,d.objsubid,d.refclassid::regclass::text as referenced_catalog,
 d.refobjid,d.refobjsubid,d.deptype
 from roots r join pg_depend d
 on d.refclassid='pg_class'::regclass and d.refobjid=r.oid
)
select root_relation,dependent_catalog,objid,objsubid,referenced_catalog,refobjid,refobjsubid,deptype
from deps order by root_relation,dependent_catalog,objid,objsubid limit 100;
```

## Result and limitations
- Query returned a maximum of 100 rows; output was truncated by the connector.
- It captures only dependencies where a referenced `pg_class` object matches a relation whose name begins `kp_` in public/private.
- It does not capture dependencies where marketplace objects depend on functions, types, operators, collations, schemas, extensions, or other non-`pg_class` objects.
- It includes indexes whose names begin `kp_` in the root-name filter, not only base relations.
- The result contains raw catalog identifiers and dependency types but does not resolve all object identities to qualified names.
- Do not persist or cite this as a complete dependency manifest; do not use it as a replay or migration plan.

## Required next extraction
Use bounded root groups of actual marketplace base relations, separately query:
1. outgoing dependencies from each marketplace object to all referenced object classes;
2. incoming dependencies from all objects that depend on marketplace relations;
3. constraints, indexes, triggers, policies and row/column dependency links;
4. routines and types referenced by marketplace objects, including extension-owned dependencies;
5. qualified object identity, owner, schema, object class and exact dependency type.

Each group must have a deterministic root list, bounded row count, pagination/count checks and a raw result artifact. No cross-catalog unbounded query.

## Release boundary
No production writes, grants/revokes, migrations, or candidate SQL execution. No schema-only dump, reconstructed baseline, complete dependency manifest, candidate reconciliation, replay tests or SHA-256 verification is claimed.

Release NO-GO. PR #1 remains a draft.
