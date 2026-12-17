# Production constraint evidence — batch 018 (constraint ordinals 171–180)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 171–180.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 171 | 19004 | `private.sponsor_proposals` (18959) | sponsor_proposals_created_by_fkey | f | 18959 | 16495 | {16} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 172 | 18979 | `private.sponsor_proposals` (18959) | sponsor_proposals_package_id_fkey | f | 18959 | 18655 | {3} | {1} | yes | FOREIGN KEY (package_id) REFERENCES private.sponsor_packages(id) ON DELETE SET NULL |
| 173 | 18973 | `private.sponsor_proposals` (18959) | sponsor_proposals_pkey | p | 18959 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 174 | 18974 | `private.sponsor_proposals` (18959) | sponsor_proposals_prospect_id_fkey | f | 18959 | 18628 | {2} | {1} | yes | FOREIGN KEY (prospect_id) REFERENCES private.sponsor_prospects(id) ON DELETE RESTRICT |
| 175 | 18994 | `private.sponsor_proposals` (18959) | sponsor_proposals_sent_by_fkey | f | 18959 | 16495 | {12} | {2} | yes | FOREIGN KEY (sent_by) REFERENCES auth.users(id) |
| 176 | 18969 | `private.sponsor_proposals` (18959) | sponsor_proposals_status_check | c | 18959 | 0 | {10} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text, 'sent'::text, 'accepted'::text, 'declined'::text])) |
| 177 | 18989 | `private.sponsor_proposals` (18959) | sponsor_proposals_template_id_fkey | f | 18959 | 18935 | {5} | {1} | yes | FOREIGN KEY (template_id) REFERENCES private.sponsor_proposal_templates(id) ON DELETE SET NULL |
| 178 | 19009 | `private.sponsor_proposals` (18959) | sponsor_proposals_updated_by_fkey | f | 18959 | 16495 | {17} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 179 | 18924 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_chairman_approved_by_fkey | f | 18890 | 16495 | {19} | {2} | yes | FOREIGN KEY (chairman_approved_by) REFERENCES auth.users(id) |
| 180 | 18913 | `private.sponsor_prospect_evaluations` (18890) | sponsor_prospect_evaluations_decision_check | c | 18890 | 0 | {15} | — | yes | CHECK (decision = ANY (ARRAY['pursue'::text, 'hold'::text, 'decline'::text])) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
