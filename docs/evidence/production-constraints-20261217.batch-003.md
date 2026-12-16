# Production constraint evidence — batch 003 (constraint ordinals 21–30)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; this page contains ordinals 21–30 in schema/relation/name/OID order.
- Exact constraint OIDs, relation identities/OIDs, types, local/referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable/deferred | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|---|
| 21 | 18082 | `private.club_financial_audit` (18070) | club_financial_audit_pkey | p | 18070 | 0 | {1} | — | yes | no/no | PRIMARY KEY (id) |
| 22 | 18259 | `private.club_financial_audit` (18070) | club_financial_audit_treasurer_record_id_fkey | f | 18070 | 18167 | {12} | {1} | yes | no/no | FOREIGN KEY (treasurer_record_id) REFERENCES private.treasurer_records(id) |
| 23 | 18014 | `private.club_financial_expenses` (18005) | club_financial_expenses_amount_kes_check | c | 18005 | 0 | {4} | — | yes | no/no | CHECK (amount_kes > 0::numeric AND amount_kes <= 100000000::numeric) |
| 24 | 18012 | `private.club_financial_expenses` (18005) | club_financial_expenses_category_check | c | 18005 | 0 | {2} | — | yes | no/no | CHECK (category = ANY (ARRAY['transport'::text, 'refreshments'::text, 'kit_equipment'::text, 'medical_first_aid'::text, 'venue_pitch'::text, 'other'::text])) |
| 25 | 18016 | `private.club_financial_expenses` (18005) | club_financial_expenses_check | c | 18005 | 0 | {6,9,10} | — | yes | no/no | CHECK (status = 'pending'::text AND reviewed_by IS NULL AND reviewed_at IS NULL OR status <> 'pending'::text) |
| 26 | 18017 | `private.club_financial_expenses` (18005) | club_financial_expenses_check1 | c | 18005 | 0 | {6,14} | — | yes | no/no | CHECK (status = 'approved'::text AND approved_ledger_entry_id IS NOT NULL OR status <> 'approved'::text) |
| 27 | 18022 | `private.club_financial_expenses` (18005) | club_financial_expenses_created_by_fkey | f | 18005 | 16495 | {7} | {2} | yes | no/no | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 28 | 18013 | `private.club_financial_expenses` (18005) | club_financial_expenses_description_check | c | 18005 | 0 | {3} | — | yes | no/no | CHECK (length(btrim(description)) >= 3 AND length(btrim(description)) <= 3000) |
| 29 | 18021 | `private.club_financial_expenses` (18005) | club_financial_expenses_pkey | p | 18005 | 0 | {1} | — | yes | no/no | PRIMARY KEY (id) |
| 30 | 18032 | `private.club_financial_expenses` (18005) | club_financial_expenses_reviewed_by_fkey | f | 18005 | 16495 | {9} | {2} | yes | no/no | FOREIGN KEY (reviewed_by) REFERENCES auth.users(id) |

- All ten rows: validated, not deferrable/deferred, local, with zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- Continue bounded pages; the catalog count is a capture-time total, not a claim that these ten rows represent all constraints.
- OIDs are cluster-local; reconcile exact qualified identities and definitions with the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
