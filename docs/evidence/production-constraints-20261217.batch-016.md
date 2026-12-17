# Production constraint evidence — batch 016 (constraint ordinals 151–160)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 151–160.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 151 | 19485 | `private.sponsor_private_details` (19471) | sponsor_private_details_updated_by_fkey | f | 19471 | 16495 | {5} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 152 | 19450 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_company_name_check | c | 19442 | 0 | {4} | — | yes | CHECK (length(btrim(company_name)) >= 2 AND length(btrim(company_name)) <= 240) |
| 153 | 19455 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_pkey | p | 19442 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 154 | 19461 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_requested_by_fkey | f | 19442 | 16495 | {3} | {2} | yes | FOREIGN KEY (requested_by) REFERENCES auth.users(id) ON DELETE CASCADE |
| 155 | 19466 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_reviewed_by_fkey | f | 19442 | 16495 | {11} | {2} | yes | FOREIGN KEY (reviewed_by) REFERENCES auth.users(id) |
| 156 | 19456 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_sponsor_record_id_fkey | f | 19442 | 17887 | {2} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE CASCADE |
| 157 | 19451 | `private.sponsor_profile_edits` (19442) | sponsor_profile_edits_status_check | c | 19442 | 0 | {10} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'submitted'::text, 'approved'::text, 'declined'::text])) |
| 158 | 18949 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_created_by_fkey | f | 18935 | 16495 | {6} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 159 | 18943 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_name_check | c | 18935 | 0 | {2} | — | yes | CHECK (length(btrim(name)) >= 2 AND length(btrim(name)) <= 160) |
| 160 | 18948 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_pkey | p | 18935 | 0 | {1} | — | yes | PRIMARY KEY (id) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
