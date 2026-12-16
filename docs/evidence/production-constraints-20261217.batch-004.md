# Production constraint evidence — batch 004 (constraint ordinals 31–40)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 31–40, ordered by schema/relation/name/OID.
- Retains constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags, and exact catalog-rendered definitions.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 31 | 18104 | `private.club_financial_expenses` (18005) | club_financial_expenses_squad_number_check | c | 18005 | 0 | {15} | — | yes | CHECK (length(btrim(squad_number)) <= 80) |
| 32 | 18015 | `private.club_financial_expenses` (18005) | club_financial_expenses_status_check | c | 18005 | 0 | {6} | — | yes | CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])) |
| 33 | 18027 | `private.club_financial_expenses` (18005) | club_financial_expenses_updated_by_fkey | f | 18005 | 16495 | {8} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 34 | 18057 | `private.club_financial_ledger` (18040) | club_financial_ledger_actor_user_id_fkey | f | 18040 | 16495 | {6} | {2} | yes | FOREIGN KEY (actor_user_id) REFERENCES auth.users(id) |
| 35 | 18256 | `private.club_financial_ledger` (18040) | club_financial_ledger_amount_kes_check | c | 18040 | 0 | {3} | — | yes | CHECK (amount_kes <> 0::numeric) |
| 36 | 18062 | `private.club_financial_ledger` (18040) | club_financial_ledger_approved_by_fkey | f | 18040 | 16495 | {7} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 37 | 18047 | `private.club_financial_ledger` (18040) | club_financial_ledger_description_check | c | 18040 | 0 | {4} | — | yes | CHECK (length(btrim(description)) >= 3 AND length(btrim(description)) <= 3000) |
| 38 | 18257 | `private.club_financial_ledger` (18040) | club_financial_ledger_entry_type_check | c | 18040 | 0 | {2} | — | yes | CHECK (entry_type = ANY (ARRAY['income'::text, 'expense'::text, 'expense_reversal'::text, 'adjustment'::text, 'opening_balance'::text])) |
| 39 | 18051 | `private.club_financial_ledger` (18040) | club_financial_ledger_pkey | p | 18040 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 40 | 18052 | `private.club_financial_ledger` (18040) | club_financial_ledger_source_expense_id_fkey | f | 18040 | 18005 | {5} | {1} | yes | FOREIGN KEY (source_expense_id) REFERENCES private.club_financial_expenses(id) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page is a subset of 517 and is not a complete FK inventory.
- OIDs are cluster-local. Reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
