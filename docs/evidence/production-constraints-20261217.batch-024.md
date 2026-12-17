# Production constraint evidence — batch 024 (constraint ordinals 231–240)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 231–240.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 231 | 18233 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_treasurer_confirmed_by_fkey | f | 18219 | 16495 | {4} | {2} | yes | FOREIGN KEY (treasurer_confirmed_by) REFERENCES auth.users(id) |
| 232 | 18243 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_updated_by_fkey | f | 18219 | 16495 | {9} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 233 | 18178 | `private.treasurer_records` (18167) | treasurer_records_amount_kes_check | c | 18167 | 0 | {4} | — | yes | CHECK (amount_kes >= 0::numeric AND amount_kes <= '100000000000'::bigint::numeric) |
| 234 | 18185 | `private.treasurer_records` (18167) | treasurer_records_created_by_fkey | f | 18167 | 16495 | {11} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 235 | 18210 | `private.treasurer_records` (18167) | treasurer_records_linked_record_id_fkey | f | 18167 | 18167 | {19} | {1} | yes | FOREIGN KEY (linked_record_id) REFERENCES private.treasurer_records(id) |
| 236 | 18179 | `private.treasurer_records` (18167) | treasurer_records_payload_check | c | 18167 | 0 | {9} | — | yes | CHECK (jsonb_typeof(payload) = 'object'::text) |
| 237 | 18184 | `private.treasurer_records` (18167) | treasurer_records_pkey | p | 18167 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 238 | 18176 | `private.treasurer_records` (18167) | treasurer_records_record_type_check | c | 18167 | 0 | {2} | — | yes | CHECK (record_type = ANY (ARRAY['income'::text, 'expense'::text, 'transport_approval'::text, 'budget'::text, 'requisition'::text, 'sponsor_fund'::text, 'member_contribution'::text, 'receipt'::text, 'financial_report'::text, 'opening_balance'::text])) |
| 239 | 18205 | `private.treasurer_records` (18167) | treasurer_records_reviewed_by_fkey | f | 18167 | 16495 | {15} | {2} | yes | FOREIGN KEY (reviewed_by) REFERENCES auth.users(id) |
| 240 | 18200 | `private.treasurer_records` (18167) | treasurer_records_sponsor_user_id_fkey | f | 18167 | 16495 | {14} | {2} | yes | FOREIGN KEY (sponsor_user_id) REFERENCES auth.users(id) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
