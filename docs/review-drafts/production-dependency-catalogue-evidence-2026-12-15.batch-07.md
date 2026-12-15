# Production dependency catalogue — batch 07 (2026-12-15)

Status: PARTIAL, READ-ONLY. Project `owvvimydkjsjlrmnzvdi`; marketplace relations in public/private whose names begin `kp_`.

## Dependency count summary

A bounded aggregate query against pg_depend returned:

| Dependent catalogue | Referenced catalogue | Dependency type | Count |
|---|---|---:|---:|
| pg_attrdef | pg_class | a | 35 |
| pg_class | pg_class | a | 21 |
| pg_class | pg_class | i | 10 |
| pg_class | pg_constraint | i | 17 |
| pg_class | pg_namespace | n | 11 |
| pg_constraint | pg_class | a | 70 |
| pg_constraint | pg_class | n | 48 |
| pg_policy | pg_class | a | 16 |
| pg_policy | pg_class | n | 51 |
| pg_trigger | pg_class | a | 1 |
| pg_type | pg_class | i | 11 |

The detailed dependency query was attempted with dependent and referenced object names, OIDs and subobject IDs. Its response was truncated by the tool transport. The partial response visibly included table row types, TOAST relations, indexes, constraints, policies, defaults and the inventory trigger, but is not treated as a complete dependency manifest.

## Scope and limitations
- This summary is an aggregate of catalogue dependencies for scoped kp_* relations, not a human-reviewed object-by-object manifest.
- Function dependencies are not proven complete by this relation-focused query.
- External dependencies outside the selected relation set and dynamic SQL references are not necessarily represented.
- Exact trigger definition and referenced function still need a separate focused capture.
- Do not use these counts as a substitute for full dependency evidence.

No production writes or candidate SQL changes were made.
