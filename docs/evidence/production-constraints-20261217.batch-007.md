# Production constraint evidence — batch 007 (constraint ordinals 61–70)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 61–70.
- Retains constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 61 | 18506 | `private.homepage_hero_audit` (18496) | homepage_hero_audit_actor_user_id_fkey | f | 18496 | 16495 | {2} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE SET NULL |
| 62 | 18500 | `private.homepage_hero_audit` (18496) | homepage_hero_audit_caption_check | c | 18496 | 0 | {4} | — | yes | CHECK (length(caption) <= 180) |
| 63 | 18505 | `private.homepage_hero_audit` (18496) | homepage_hero_audit_pkey | p | 18496 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 64 | 22164 | `private.kp_creator_application_notes` (22154) | kp_creator_application_notes_application_id_fkey | f | 22154 | 22122 | {2} | {1} | yes | FOREIGN KEY (application_id) REFERENCES kp_creator_applications(id) ON DELETE RESTRICT |
| 65 | 22159 | `private.kp_creator_application_notes` (22154) | kp_creator_application_notes_note_check | c | 22154 | 0 | {4} | — | yes | CHECK (char_length(btrim(note)) >= 1 AND char_length(btrim(note)) <= 2000) |
| 66 | 22163 | `private.kp_creator_application_notes` (22154) | kp_creator_application_notes_pkey | p | 22154 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 67 | 22169 | `private.kp_creator_application_notes` (22154) | kp_creator_application_notes_reviewer_user_id_fkey | f | 22154 | 16495 | {3} | {2} | yes | FOREIGN KEY (reviewer_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 68 | 22308 | `private.kp_inventory_events` (22293) | kp_inventory_events_actor_user_id_fkey | f | 22293 | 16495 | {7} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 69 | 22298 | `private.kp_inventory_events` (22293) | kp_inventory_events_event_type_check | c | 22293 | 0 | {3} | — | yes | CHECK (event_type = ANY (ARRAY['opening'::text, 'restock'::text, 'reserve'::text, 'release'::text, 'sale'::text, 'adjustment'::text, 'return'::text])) |
| 70 | 22302 | `private.kp_inventory_events` (22293) | kp_inventory_events_pkey | p | 22293 | 0 | {1} | — | yes | PRIMARY KEY (id) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- The marketplace tables are part of the existing production catalog; this evidence does not authorize schema changes or establish that candidate migrations match them.
- OIDs are cluster-local; reconcile exact qualified identities and definitions with the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
