# Production constraint evidence — batch 019 (constraint ordinals 181–190)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 181–190.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 181 | 18929 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_evaluated_by_fkey | f | 18890 | 16495 | {21} | {2} | yes | FOREIGN KEY (evaluated_by) REFERENCES auth.users(id) |
| 182 | 18918 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_pkey | p | 18890 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 183 | 18919 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_prospect_id_fkey | f | 18890 | 18628 | {2} | {1} | yes | FOREIGN KEY (prospect_id) REFERENCES private.sponsor_prospects(id) ON DELETE CASCADE |
| 184 | 18912 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_rating_band_check | c | 18890 | 0 | {6} | — | yes | CHECK (rating_band = ANY (ARRAY['strong'::text, 'medium'::text, 'weak'::text])) |
| 185 | 18914 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_requested_decision_check | c | 18890 | 0 | {16} | — | yes | CHECK (requested_decision = ANY (ARRAY['pursue'::text, 'hold'::text, 'decline'::text])) |
| 186 | 18911 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_weighted_score_check | c | 18890 | 0 | {5} | — | yes | CHECK (weighted_score >= 0::numeric AND weighted_score <= 100::numeric) |
| 187 | 18645 | `private.sponsor_prospects` (18628) | sponsor_prospects_created_by_fkey | f | 18628 | 16495 | {11} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 188 | 18644 | `private.sponsor_prospects` (18628) | sponsor_prospects_pkey | p | 18628 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 189 | 18640 | `private.sponsor_prospects` (18628) | sponsor_prospects_publication_status_check | c | 18628 | 0 | {10} | — | yes | CHECK (publication_status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 190 | 18638 | `private.sponsor_prospects` (18628) | sponsor_prospects_sponsor_name_check | c | 18628 | 0 | {2} | — | yes | CHECK (length(btrim(sponsor_name)) >= 2 AND length(btrim(sponsor_name)) <= 240) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
