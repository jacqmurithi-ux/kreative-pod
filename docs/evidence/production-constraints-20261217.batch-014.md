# Production constraint evidence — batch 014 (constraint ordinals 131–140)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 131–140.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 131 | 18752 | `private.sponsor_contributions` (18718) | sponsor_contributions_updated_by_fkey | f | 18718 | 16495 | {13} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 132 | 18880 | `private.sponsor_evaluation_settings` (18873) | sponsor_evaluation_settings_id_check | c | 18873 | 0 | {1} | — | yes | CHECK (id) |
| 133 | 18884 | `private.sponsor_evaluation_settings` (18873) | sponsor_evaluation_settings_pkey | p | 18873 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 134 | 18885 | `private.sponsor_evaluation_settings` (18873) | sponsor_evaluation_settings_updated_by_fkey | f | 18873 | 16495 | {4} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 135 | 19525 | `private.sponsor_media_shares` (19521) | sponsor_media_shares_media_table_check | c | 19521 | 0 | {1} | — | yes | CHECK (media_table = ANY (ARRAY['social_posts'::text, 'fan_gallery'::text])) |
| 136 | 19529 | `private.sponsor_media_shares` (19521) | sponsor_media_shares_pkey | p | 19521 | 0 | {1,2,3} | — | yes | PRIMARY KEY (media_table, media_record_id, sponsor_record_id) |
| 137 | 19535 | `private.sponsor_media_shares` (19521) | sponsor_media_shares_shared_by_fkey | f | 19521 | 16495 | {4} | {2} | yes | FOREIGN KEY (shared_by) REFERENCES auth.users(id) |
| 138 | 19530 | `private.sponsor_media_shares` (19521) | sponsor_media_shares_sponsor_record_id_fkey | f | 19521 | 17887 | {3} | {1} | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE CASCADE |
| 139 | 18672 | `private.sponsor_packages` (18655) | sponsor_packages_created_by_fkey | f | 18655 | 16495 | {9} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 140 | 18664 | `private.sponsor_packages` (18655) | sponsor_packages_name_check | c | 18655 | 0 | {2} | — | yes | CHECK (length(btrim(name)) >= 2 AND length(btrim(name)) <= 160) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- The media-shares FK points to `private.club_records`; the polymorphic media reference is guarded by the recorded CHECK, not a conventional FK in this page.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
