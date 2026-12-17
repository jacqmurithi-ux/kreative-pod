# Production constraint evidence — batch 032 (constraint ordinals 311–320)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 311–320.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 311 | 20579 | `public.kit_items` (20559) | kit_item_quantity_breakdown_check | c | 20559 | 0 | {7,8,9,6} | — | yes | no | no | yes | 0 | no | CHECK ((quantity_usable + quantity_damaged + quantity_missing) <= quantity_total) |
| 312 | 20571 | `public.kit_items` (20559) | kit_items_category_check | c | 20559 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (category = ANY (ARRAY['jersey'::text, 'bibs'::text, 'cones'::text, 'ball'::text, 'goal_nets'::text, 'first_aid_kit'::text, 'other'::text])) |
| 313 | 20575 | `public.kit_items` (20559) | kit_items_check | c | 20559 | 0 | {7,6} | — | yes | no | no | yes | 0 | no | CHECK (quantity_usable >= 0 AND quantity_usable <= quantity_total) |
| 314 | 20584 | `public.kit_items` (20559) | kit_items_custodian_id_fkey | f | 20559 | 16495 | {11} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (custodian_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 315 | 20572 | `public.kit_items` (20559) | kit_items_name_check | c | 20559 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(TRIM(BOTH FROM name)) > 0) |
| 316 | 20583 | `public.kit_items` (20559) | kit_items_pkey | p | 20559 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 317 | 20576 | `public.kit_items` (20559) | kit_items_quantity_damaged_check | c | 20559 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (quantity_damaged >= 0) |
| 318 | 20577 | `public.kit_items` (20559) | kit_items_quantity_missing_check | c | 20559 | 0 | {9} | — | yes | no | no | yes | 0 | no | CHECK (quantity_missing >= 0) |
| 319 | 20574 | `public.kit_items` (20559) | kit_items_quantity_total_check | c | 20559 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (quantity_total >= 0) |
| 320 | 20578 | `public.kit_items` (20559) | kit_items_status_check | c | 20559 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['good'::text, 'fair'::text, 'needs_repair'::text, 'unusable'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
