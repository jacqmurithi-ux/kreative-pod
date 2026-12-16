# Production constraint dependency edges — batch 001

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Catalogs: pg_constraint, pg_class, pg_namespace, pg_depend.
- Scope: kp_*/shop_* source relations; ordered by schema, relation, constraint; LIMIT 10 OFFSET 0.
- Result: 10 catalog dependency rows. A constraint can produce multiple pg_depend rows; these are dependency edges, not unique constraint counts.

| Constraint | Source relation | Referenced relation | Type | deptype | Referenced catalog | referenced OID |
|---|---|---|---|---|---|---:|
| kp_creator_application_notes_application_id_fkey | private.kp_creator_application_notes | public.kp_creator_applications | f | a | pg_class | 22154 |
| kp_creator_application_notes_application_id_fkey | private.kp_creator_application_notes | public.kp_creator_applications | f | n | pg_class | 22122 |
| kp_creator_application_notes_application_id_fkey | private.kp_creator_application_notes | public.kp_creator_applications | f | n | pg_class | 22139 |
| kp_creator_application_notes_note_check | private.kp_creator_application_notes | — | c | a | pg_class | 22154 |
| kp_creator_application_notes_note_check | private.kp_creator_application_notes | — | c | n | pg_class | 22154 |
| kp_creator_application_notes_pkey | private.kp_creator_application_notes | — | p | a | pg_class | 22154 |
| kp_creator_application_notes_reviewer_user_id_fkey | private.kp_creator_application_notes | auth.users | f | n | pg_class | 16500 |
| kp_creator_application_notes_reviewer_user_id_fkey | private.kp_creator_application_notes | auth.users | f | n | pg_class | 16495 |
| kp_creator_application_notes_reviewer_user_id_fkey | private.kp_creator_application_notes | — | f | a | pg_class | 22154 |
| kp_inventory_events_actor_user_id_fkey | private.kp_inventory_events | auth.users | f | a | pg_class | 22293 |

## Interpretation and limitations

- PostgreSQL OIDs are database-local identifiers; use qualified object identity and definitions for cross-export reconciliation. OIDs may differ in a reconstructed database.
- deptype values are preserved exactly as returned. The query includes multiple dependency records per constraint, including source-relation and referenced-object edges.
- This is only the first ten rows. Continue bounded pages and capture all object classes (relations, indexes, constraints, routines, triggers, rewrite rules, types, sequences, extensions).
- pg_depend does not capture every relation access embedded in PL/pgSQL source text.
- No production writes, grants, revokes or candidate migrations were executed.
