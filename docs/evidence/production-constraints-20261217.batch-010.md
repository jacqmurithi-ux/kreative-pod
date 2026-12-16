# Production constraint evidence — batch 010 (constraint ordinals 91–100)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 91–100.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 91 | 19107 | `private.role_assignments` (17700) | role_assignments_role_key_check | c | 17700 | 0 | {3} | — | yes | CHECK (role_key = ANY (ARRAY['chairman'::text, 'vice_chairman'::text, 'secretary'::text, 'team_manager'::text, 'treasurer'::text, 'coach'::text, 'sponsor_lead'::text, 'sponsor'::text, 'media_team'::text])) |
| 92 | 17713 | `private.role_assignments` (17700) | role_assignments_user_id_fkey | f | 17700 | 16495 | {2} | {2} | yes | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE RESTRICT |
| 93 | 18310 | `private.secretary_records` (18285) | secretary_records_approved_by_fkey | f | 18285 | 16495 | {7} | {2} | yes | FOREIGN KEY (approved_by) REFERENCES auth.users(id) |
| 94 | 18300 | `private.secretary_records` (18285) | secretary_records_created_by_fkey | f | 18285 | 16495 | {5} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 95 | 18294 | `private.secretary_records` (18285) | secretary_records_data_check | c | 18285 | 0 | {3} | — | yes | CHECK (jsonb_typeof(data) = 'object'::text) |
| 96 | 18299 | `private.secretary_records` (18285) | secretary_records_pkey | p | 18285 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 97 | 18295 | `private.secretary_records` (18285) | secretary_records_publication_status_check | c | 18285 | 0 | {4} | — | yes | CHECK (publication_status = ANY (ARRAY['draft'::text, 'approved'::text, 'archived'::text])) |
| 98 | 18293 | `private.secretary_records` (18285) | secretary_records_section_key_check | c | 18285 | 0 | {2} | — | yes | CHECK (section_key = ANY (ARRAY['meeting'::text, 'correspondence'::text, 'registration'::text, 'membership'::text, 'document'::text, 'notice'::text, 'election'::text, 'report'::text])) |
| 99 | 18305 | `private.secretary_records` (18285) | secretary_records_updated_by_fkey | f | 18285 | 16495 | {6} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 100 | 21770 | `private.shop_checkout_rate_limits` (21767) | shop_checkout_rate_limits_ip_hash_check | c | 21767 | 0 | {1} | — | yes | CHECK (length(ip_hash) = 64) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- This page includes the existing `private.shop_checkout_rate_limits` relation; the evidence is observational only and does not imply any change to its configuration or RLS.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
