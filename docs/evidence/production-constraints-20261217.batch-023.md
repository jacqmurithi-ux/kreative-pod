# Production constraint evidence — batch 023 (constraint ordinals 221–230)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 221–230.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 221 | 18161 | `private.tm_records` (17941) | tm_records_treasurer_reviewed_by_fkey | f | 17941 | 16495 | {12} | {2} | yes | FOREIGN KEY (treasurer_reviewed_by) REFERENCES auth.users(id) |
| 222 | 18166 | `private.tm_records` (17941) | tm_records_treasurer_status_check | c | 17941 | 0 | {11} | — | yes | CHECK (treasurer_status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'queried'::text])) |
| 223 | 17961 | `private.tm_records` (17941) | tm_records_updated_by_fkey | f | 17941 | 16495 | {6} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 224 | 18225 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_amount_kes_check | c | 18219 | 0 | {2} | — | yes | CHECK (amount_kes >= 0::numeric AND amount_kes <= '100000000000'::bigint::numeric) |
| 225 | 18238 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_chairman_confirmed_by_fkey | f | 18219 | 16495 | {6} | {2} | yes | FOREIGN KEY (chairman_confirmed_by) REFERENCES auth.users(id) |
| 226 | 18227 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_check | c | 18219 | 0 | {4,5} | — | yes | CHECK ((treasurer_confirmed_by IS NULL) = (treasurer_confirmed_at IS NULL)) |
| 227 | 18228 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_check1 | c | 18219 | 0 | {6,7} | — | yes | CHECK ((chairman_confirmed_by IS NULL) = (chairman_confirmed_at IS NULL)) |
| 228 | 18224 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_id_check | c | 18219 | 0 | {1} | — | yes | CHECK (id) |
| 229 | 18226 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_note_check | c | 18219 | 0 | {3} | — | yes | CHECK (length(btrim(note)) >= 3 AND length(btrim(note)) <= 1000) |
| 230 | 18232 | `private.treasurer_opening_balance` (18219) | treasurer_opening_balance_pkey | p | 18219 | 0 | {1} | — | yes | PRIMARY KEY (id) |

- All ten rows: validated, non-deferrable, non-deferred, local, inheritance count zero. `connoinherit=true` for FK/PK rows and false for CHECK rows.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
