# Production constraint evidence — batch 011 (constraint ordinals 101–110)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 101–110.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 101 | 21775 | `private.shop_checkout_rate_limits` (21767) | shop_checkout_rate_limits_pkey | p | 21767 | 0 | {1} | — | yes | PRIMARY KEY (ip_hash) |
| 102 | 21771 | `private.shop_checkout_rate_limits` (21767) | shop_checkout_rate_limits_request_count_check | c | 21767 | 0 | {3} | — | yes | CHECK (request_count >= 1 AND request_count <= 1000) |
| 103 | 18691 | `private.sponsor_agreements` (18682) | sponsor_agreements_amount_kes_check | c | 18682 | 0 | {7} | — | yes | CHECK (amount_kes IS NULL OR amount_kes >= 0::numeric) |
| 104 | 18693 | `private.sponsor_agreements` (18682) | sponsor_agreements_check | c | 18682 | 0 | {6,5} | — | yes | CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date) |
| 105 | 18708 | `private.sponsor_agreements` (18682) | sponsor_agreements_created_by_fkey | f | 18682 | 16495 | {13} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 106 | 18703 | `private.sponsor_agreements` (18682) | sponsor_agreements_package_id_fkey | f | 18682 | 18655 | {4} | {1} | yes | FOREIGN KEY (package_id) REFERENCES private.sponsor_packages(id) ON DELETE SET NULL |
| 107 | 18697 | `private.sponsor_agreements` (18682) | sponsor_agreements_pkey | p | 18682 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 108 | 18698 | `private.sponsor_agreements` (18682) | sponsor_agreements_sponsor_record_id_fkey | f | 18682 | 17887 | {2} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE SET NULL |
| 109 | 18692 | `private.sponsor_agreements` (18682) | sponsor_agreements_status_check | c | 18682 | 0 | {12} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'active'::text, 'expired'::text, 'renewal_pending'::text, 'closed'::text])) |
| 110 | 18713 | `private.sponsor_agreements` (18682) | sponsor_agreements_updated_by_fkey | f | 18682 | 16495 | {14} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page includes existing shop rate-limit constraints; no configuration or RLS change is implied.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
