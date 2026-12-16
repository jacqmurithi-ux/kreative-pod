# Marketplace reverse dependency-class counts — batch 42

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Scope: direct `pg_depend` rows where referenced objects are marketplace relations or functions named `kp_%` in public/private schemas.
- Counts are grouped by referenced catalogue, dependency type and dependent catalogue. This is a reverse-direction class inventory, not a complete object-by-object or transitive dependency manifest.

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
  WHERE (d.refclassid='pg_class'::regclass AND d.refobjid IN (SELECT oid FROM kp_rel))
     OR (d.refclassid='pg_proc'::regclass AND d.refobjid IN (SELECT oid FROM kp_proc))
)
SELECT refclassid::regclass::text AS referenced_catalog,
       deptype,
       classid::regclass::text AS dependent_catalog,
       count(*) AS dependency_rows
FROM scoped
GROUP BY refclassid, deptype, classid
ORDER BY referenced_catalog, deptype, dependent_catalog;
```

## Returned counts

| Referenced catalogue | Dependency type | Dependent catalogue | Rows |
|---|:---:|---|---:|
| pg_class | a | pg_attrdef | 35 |
| pg_class | a | pg_class | 21 |
| pg_class | a | pg_constraint | 70 |
| pg_class | a | pg_policy | 16 |
| pg_class | a | pg_trigger | 1 |
| pg_class | i | pg_class | 10 |
| pg_class | i | pg_type | 11 |
| pg_class | n | pg_constraint | 48 |
| pg_class | n | pg_policy | 51 |
| pg_proc | n | pg_policy | 21 |
| pg_proc | n | pg_trigger | 1 |

## Interpretation

- The 16 policy dependencies and one trigger dependency are consistent with the captured marketplace policy and trigger scope, but the counts alone do not replace exact per-object definitions.
- Relation references are used by defaults, constraints, indexes, policies and the variant inventory trigger.
- Function references are used by policies and the inventory initialization trigger.
- A complete dependency manifest still requires object-level records for each dependency edge, reverse references outside the KP object name filter, and a bounded transitive walk with cycle handling.
- Do not treat this summary as a reconstructable DDL export.

No production writes, candidate SQL changes, admin provisioning, merges or deployments.
