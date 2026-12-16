# Production constraint evidence — batch 015 (constraint ordinals 141–150)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 141–150.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 141 | 18671 | `private.sponsor_packages` (18655) | sponsor_packages_pkey | p | 18655 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 142 | 18666 | `private.sponsor_packages` (18655) | sponsor_packages_price_kes_check | c | 18655 | 0 | {5} | — | yes | CHECK (price_kes IS NULL OR price_kes >= 0::numeric) |
| 143 | 18667 | `private.sponsor_packages` (18655) | sponsor_packages_status_check | c | 18655 | 0 | {8} | — | yes | CHECK (status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 144 | 18665 | `private.sponsor_packages` (18655) | sponsor_packages_tier_check | c | 18655 | 0 | {3} | — | yes | CHECK (tier = ANY (ARRAY['kit'::text, 'match_day'::text, 'training'::text, 'website_social'::text, 'community_partner'::text, 'other'::text])) |
| 145 | 18677 | `private.sponsor_packages` (18655) | sponsor_packages_updated_by_fkey | f | 18655 | 16495 | {10} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 146 | 19498 | `private.sponsor_portal_notifications` (19490) | sponsor_portal_notifications_pkey | p | 19490 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 147 | 19499 | `private.sponsor_portal_notifications` (19490) | sponsor_portal_notifications_recipient_user_id_fkey | f | 19490 | 16495 | {2} | {2} | yes | FOREIGN KEY (recipient_user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| 148 | 19504 | `private.sponsor_portal_notifications` (19490) | sponsor_portal_notifications_sponsor_record_id_fkey | f | 19490 | 17887 | {3} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE CASCADE |
| 149 | 19479 | `private.sponsor_private_details` (19471) | sponsor_private_details_pkey | p | 19471 | 0 | {1} | — | yes | PRIMARY KEY (sponsor_record_id) |
| 150 | 19480 | `private.sponsor_private_details` (19471) | sponsor_private_details_sponsor_record_id_fkey | f | 19471 | 17887 | {1} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE CASCADE |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
