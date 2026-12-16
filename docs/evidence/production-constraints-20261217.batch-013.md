# Production constraint evidence — batch 013 (constraint ordinals 121–130)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 121–130.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 121 | 18737 | `private.sponsor_contributions` (18718) | sponsor_contributions_agreement_id_fkey | f | 18718 | 18682 | {2} | {1} | yes | FOREIGN KEY (agreement_id) REFERENCES private.sponsor_agreements(id) ON DELETE SET NULL |
| 122 | 18731 | `private.sponsor_contributions` (18718) | sponsor_contributions_check | c | 18718 | 0 | {4,5} | — | yes | CHECK (contribution_kind <> 'cash'::text OR pledged_amount_kes IS NOT NULL) |
| 123 | 18732 | `private.sponsor_contributions` (18718) | sponsor_contributions_check1 | c | 18718 | 0 | {8,10} | — | yes | CHECK ((receipt_status <> ALL (ARRAY['received'::text, 'part_received'::text])) OR treasurer_confirmed_by IS NOT NULL) |
| 124 | 18727 | `private.sponsor_contributions` (18718) | sponsor_contributions_contribution_kind_check | c | 18718 | 0 | {4} | — | yes | CHECK (contribution_kind = ANY (ARRAY['cash'::text, 'in_kind'::text])) |
| 125 | 18747 | `private.sponsor_contributions` (18718) | sponsor_contributions_created_by_fkey | f | 18718 | 16495 | {12} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 126 | 18736 | `private.sponsor_contributions` (18718) | sponsor_contributions_pkey | p | 18718 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 127 | 18728 | `private.sponsor_contributions` (18718) | sponsor_contributions_pledged_amount_kes_check | c | 18718 | 0 | {5} | — | yes | CHECK (pledged_amount_kes IS NULL OR pledged_amount_kes >= 0::numeric) |
| 128 | 18729 | `private.sponsor_contributions` (18718) | sponsor_contributions_receipt_status_check | c | 18718 | 0 | {8} | — | yes | CHECK (receipt_status = ANY (ARRAY['pledged'::text, 'part_received'::text, 'received'::text, 'cancelled'::text])) |
| 129 | 18730 | `private.sponsor_contributions` (18718) | sponsor_contributions_received_amount_kes_check | c | 18718 | 0 | {9} | — | yes | CHECK (received_amount_kes >= 0::numeric) |
| 130 | 18742 | `private.sponsor_contributions` (18718) | sponsor_contributions_treasurer_confirmed_by_fkey | f | 18718 | 16495 | {10} | {2} | yes | FOREIGN KEY (treasurer_confirmed_by) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
