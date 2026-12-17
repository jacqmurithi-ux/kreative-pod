# Production constraint evidence — batch 017 (constraint ordinals 161–170)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 161–170.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 161 | 19083 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_status_check | c | 18935 | 0 | {10} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text])) |
| 162 | 18944 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_template_kind_check | c | 18935 | 0 | {3} | — | yes | CHECK (template_kind = ANY (ARRAY['kit_sponsor'::text, 'match_day_sponsor'::text, 'community_partner'::text, 'custom'::text])) |
| 163 | 18954 | `private.sponsor_proposal_templates` (18935) | sponsor_proposal_templates_updated_by_fkey | f | 18935 | 16495 | {7} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 164 | 19030 | `private.sponsor_proposal_versions` (19015) | sponsor_proposal_versions_changed_by_fkey | f | 19015 | 16495 | {6} | {2} | yes | FOREIGN KEY (changed_by) REFERENCES auth.users(id) |
| 165 | 19022 | `private.sponsor_proposal_versions` (19015) | sponsor_proposal_versions_pkey | p | 19015 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 166 | 19025 | `private.sponsor_proposal_versions` (19015) | sponsor_proposal_versions_proposal_id_fkey | f | 19015 | 18959 | {2} | {1} | yes | FOREIGN KEY (proposal_id) REFERENCES private.sponsor_proposals(id) ON DELETE CASCADE |
| 167 | 19024 | `private.sponsor_proposal_versions` (19015) | sponsor_proposal_versions_proposal_id_version_no_key | u | 19015 | 0 | {2,3} | — | yes | UNIQUE (proposal_id, version_no) |
| 168 | 18984 | `private.sponsor_proposals` (18959) | sponsor_proposals_agreement_id_fkey | f | 18959 | 18682 | {4} | {1} | yes | FOREIGN KEY (agreement_id) REFERENCES private.sponsor_agreements(id) ON DELETE SET NULL |
| 169 | 18968 | `private.sponsor_proposals` (18959) | sponsor_proposals_amount_kes_check | c | 18959 | 0 | {8} | — | yes | CHECK (amount_kes IS NULL OR amount_kes >= 0::numeric) |
| 170 | 18999 | `private.sponsor_proposals` (18959) | sponsor_proposals_approved_by_fkey | f | 18959 | 16495 | {14} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK/UNIQUE rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
