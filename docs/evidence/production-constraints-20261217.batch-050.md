# Production constraint evidence — batch 050 (constraint ordinals 491–500)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog scope: public/private; deterministic ordering by schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 491 | 21144 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_interests_check | c | 21133 | 0 | {7} | — | yes | no | no | yes | 0 | no | CHECK (cardinality(interests) >= 1 AND cardinality(interests) <= 6 AND interests <@ ARRAY['Kit'::text, 'Match day'::text, 'Training'::text, 'Website / social'::text, 'Community partner'::text, 'Other'::text]) |
| 492 | 21151 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_linked_sponsor_record_id_fkey | f | 21133 | 17887 | {12} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (linked_sponsor_record_id) REFERENCES private.club_records(id) |
| 493 | 21145 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_message_check | c | 21133 | 0 | {8} | — | yes | no | no | yes | 0 | no | CHECK (message IS NULL OR char_length(message) <= 2000) |
| 494 | 21140 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_name_check | c | 21133 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (char_length(btrim(name)) >= 2 AND char_length(btrim(name)) <= 120) |
| 495 | 21143 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_phone_check | c | 21133 | 0 | {6} | — | yes | no | no | yes | 0 | no | CHECK (phone IS NULL OR char_length(phone) <= 40) |
| 496 | 21150 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_pkey | p | 21133 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 497 | 21146 | `public.sponsor_enquiries` (21133) | sponsor_enquiries_status_check | c | 21133 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['new'::text, 'contacted'::text, 'in_discussion'::text, 'agreement_reached'::text, 'account_setup'::text, 'linked'::text])) |
| 498 | 21237 | `public.sponsor_mockups` (21207) | sponsor_mockups_approved_by_fkey | f | 21207 | 16495 | {13} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 499 | 21227 | `public.sponsor_mockups` (21207) | sponsor_mockups_created_by_fkey | f | 21207 | 16495 | {9} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 500 | 21217 | `public.sponsor_mockups` (21207) | sponsor_mockups_description_check | c | 21207 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (char_length(description) <= 1000) |

- All ten rows are validated and non-deferrable/non-deferred, local, with inheritance count zero; no-inherit values shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
