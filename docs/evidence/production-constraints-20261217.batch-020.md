# Production constraint evidence — batch 020 (constraint ordinals 191–200)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 191–200.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 191 | 18639 | `private.sponsor_prospects` (18628) | sponsor_prospects_stage_check | c | 18628 | 0 | {4} | — | yes | CHECK (stage = ANY (ARRAY['identified'::text, 'contacted'::text, 'meeting'::text, 'proposal_sent'::text, 'negotiating'::text, 'won'::text, 'declined'::text])) |
| 192 | 18650 | `private.sponsor_prospects` (18628) | sponsor_prospects_updated_by_fkey | f | 18628 | 16495 | {12} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 193 | 18826 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_created_by_fkey | f | 18811 | 16495 | {8} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 194 | 18825 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_pkey | p | 18811 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 195 | 19520 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_request_type_check | c | 18811 | 0 | {4} | — | yes | CHECK (request_type = ANY (ARRAY['sponsor_post_or_graphic'::text, 'letter_or_document'::text, 'change'::text, 'report'::text, 'logo_update'::text, 'meeting'::text, 'other'::text])) |
| 196 | 19514 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_requested_by_fkey | f | 18811 | 16495 | {13} | {2} | yes | FOREIGN KEY (requested_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 197 | 19509 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_sponsor_record_id_fkey | f | 18811 | 17887 | {12} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE SET NULL |
| 198 | 18821 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_status_check | c | 18811 | 0 | {7} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'submitted'::text, 'in_progress'::text, 'completed'::text, 'declined'::text])) |
| 199 | 19519 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_target_role_check | c | 18811 | 0 | {3} | — | yes | CHECK (target_role = ANY (ARRAY['media_team'::text, 'secretary'::text, 'sponsor_lead'::text])) |
| 200 | 18831 | `private.sponsor_role_requests` (18811) | sponsor_role_requests_updated_by_fkey | f | 18811 | 16495 | {9} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
