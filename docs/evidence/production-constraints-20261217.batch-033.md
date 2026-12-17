# Production constraint evidence — batch 033 (constraint ordinals 321–330)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 321–330.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 321 | 20589 | `public.kit_items` (20559) | kit_items_updated_by_fkey | f | 20559 | 16495 | {15} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 322 | 20573 | `public.kit_items` (20559) | kit_items_usage_type_check | c | 20559 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (usage_type = ANY (ARRAY['match_day'::text, 'training'::text, 'both'::text])) |
| 323 | 20664 | `public.kit_managers` (20652) | kit_managers_assigned_by_fkey | f | 20652 | 16495 | {2} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (assigned_by) REFERENCES auth.users(id) |
| 324 | 20658 | `public.kit_managers` (20652) | kit_managers_pkey | p | 20652 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (user_id) |
| 325 | 20659 | `public.kit_managers` (20652) | kit_managers_user_id_fkey | f | 20652 | 16495 | {1} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 326 | 20621 | `public.kit_movements` (20614) | kit_movements_action_check | c | 20614 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (action = ANY (ARRAY['issued'::text, 'returned'::text, 'lost'::text, 'damaged'::text, 'repaired'::text, 'replaced'::text])) |
| 327 | 20642 | `public.kit_movements` (20614) | kit_movements_fixture_id_fkey | f | 20614 | 17887 | {7} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (fixture_id) REFERENCES private.club_records(id) ON DELETE SET NULL |
| 328 | 20632 | `public.kit_movements` (20614) | kit_movements_from_person_fkey | f | 20614 | 16495 | {5} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (from_person) REFERENCES auth.users(id) ON DELETE SET NULL |
| 329 | 20627 | `public.kit_movements` (20614) | kit_movements_kit_item_id_fkey | f | 20614 | 20559 | {2} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (kit_item_id) REFERENCES kit_items(id) ON DELETE RESTRICT |
| 330 | 20626 | `public.kit_movements` (20614) | kit_movements_pkey | p | 20614 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
