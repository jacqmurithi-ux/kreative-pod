# Marketplace dependency inventory — batch 40

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Scope: direct `pg_depend` rows where dependent objects are marketplace relations or marketplace functions named `kp_%` in schemas `public` and `private`.
- This is a bounded dependency-class summary. It is not a transitive dependency closure and does not include every dependency direction or referenced object definition.

## Query

```sql
WITH kp_rel AS (
  SELECT c.oid FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('public','private') AND c.relname LIKE 'kp_%'
), kp_proc AS (
  SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN ('public','private') AND p.proname LIKE 'kp_%'
), scoped AS (
  SELECT d.* FROM pg_depend d
  WHERE (d.classid='pg_class'::regclass AND d.objid IN (SELECT oid FROM kp_rel))
     OR (d.classid='pg_proc'::regclass AND d.objid IN (SELECT oid FROM kp_proc))
)
SELECT classid::regclass::text AS dependent_catalog,
       deptype,
       refclassid::regclass::text AS referenced_catalog,
       count(*) AS dependency_rows
FROM scoped
GROUP BY classid, deptype, refclassid
ORDER BY dependent_catalog, deptype, referenced_catalog;
```

## Returned dependency-class counts

| Dependent catalogue | Dependency type | Referenced catalogue | Rows |
|---|:---:|---|---:|
| pg_class | a | pg_class | 21 |
| pg_class | i | pg_constraint | 17 |
| pg_class | n | pg_namespace | 11 |
| pg_proc | n | pg_language | 5 |
| pg_proc | n | pg_namespace | 7 |

## Interpretation and limits

- Relation/index dependencies in this result include column-level automatic dependencies, internal index-to-constraint dependencies and normal relation-to-schema dependencies.
- Function rows show language and schema dependencies only in this selected dependent-object direction.
- Earlier bounded captures separately recorded relation/function dependency detail, but those do not establish complete transitive closure.
- Next required steps: capture exact referenced object identities and reverse dependencies in bounded batches; reconcile trigger-to-function, constraint-to-relation, index-to-constraint, type-to-relation, and extension ownership edges. Include empty-result evidence for each queried class.
- No production writes, candidate SQL changes, admin provisioning, merges or deployments.
