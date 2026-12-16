# Production constraint evidence — batch 006 (constraint ordinals 51–60)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; this page contains ordinals 51–60.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 51 | 17907 | `private.club_records` (17887) | club_records_updated_by_fkey | f | 17887 | 16495 | {6} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 52 | 18142 | `private.coach_records` (18117) | coach_records_approved_by_fkey | f | 18117 | 16495 | {9} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 53 | 18127 | `private.coach_records` (18117) | coach_records_check | c | 18117 | 0 | {4,9,10} | — | yes | CHECK (publication_status = 'approved'::text AND approved_by IS NOT NULL AND approved_at IS NOT NULL OR publication_status <> 'approved'::text) |
| 54 | 18132 | `private.coach_records` (18117) | coach_records_created_by_fkey | f | 18117 | 16495 | {5} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 55 | 18125 | `private.coach_records` (18117) | coach_records_data_check | c | 18117 | 0 | {3} | — | yes | CHECK (jsonb_typeof(data) = 'object'::text) |
| 56 | 18131 | `private.coach_records` (18117) | coach_records_pkey | p | 18117 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 57 | 18126 | `private.coach_records` (18117) | coach_records_publication_status_check | c | 18117 | 0 | {4} | — | yes | CHECK (publication_status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 58 | 18124 | `private.coach_records` (18117) | coach_records_section_key_check | c | 18117 | 0 | {2} | — | yes | CHECK (section_key = ANY (ARRAY['training_plans'::text, 'training_attendance'::text, 'match_selection'::text, 'tactics_match_prep'::text, 'player_performance'::text, 'match_analysis'::text, 'player_development'::text])) |
| 59 | 18137 | `private.coach_records` (18117) | coach_records_updated_by_fkey | f | 18117 | 16495 | {6} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 60 | 18501 | `private.homepage_hero_audit` (18496) | homepage_hero_audit_action_key_check | c | 18496 | 0 | {5} | — | yes | CHECK (action_key = ANY (ARRAY['created'::text, 'updated'::text, 'removed'::text, 'expired'::text, 'image_replaced'::text, 'reordered'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page is not the complete constraint or foreign-key inventory.
- OIDs are cluster-local; reconcile exact qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
