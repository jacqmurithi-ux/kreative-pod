# Production constraint evidence — batch 012 (constraint ordinals 111–120)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 111–120.
- Exact constraint/relation OIDs, referenced relation OIDs, key attnums, validation/deferral flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|---|
| 111 | 18769 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_agreement_id_fkey | f | 18757 | 18682 | {2} | {1} | yes | FOREIGN KEY (agreement_id) REFERENCES private.sponsor_agreements(id) ON DELETE CASCADE |
| 112 | 18764 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_benefit_key_check | c | 18757 | 0 | {4} | — | yes | CHECK (benefit_key = ANY (ARRAY['logo_on_kit'::text, 'match_banner'::text, 'social_posts'::text, 'match_announcements'::text, 'other'::text])) |
| 113 | 18774 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_completed_by_fkey | f | 18757 | 16495 | {9} | {2} | yes | FOREIGN KEY (completed_by) REFERENCES auth.users(id) |
| 114 | 18779 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_created_by_fkey | f | 18757 | 16495 | {10} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 115 | 18768 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_pkey | p | 18757 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 116 | 18784 | `private.sponsor_benefit_delivery` (18757) | sponsor_benefit_delivery_updated_by_fkey | f | 18757 | 16495 | {11} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 117 | 18796 | `private.sponsor_communications` (18789) | sponsor_communications_communication_type_check | c | 18789 | 0 | {3} | — | yes | CHECK (communication_type = ANY (ARRAY['call'::text, 'meeting'::text, 'email'::text, 'follow_up'::text, 'other'::text])) |
| 118 | 18801 | `private.sponsor_communications` (18789) | sponsor_communications_created_by_fkey | f | 18789 | 16495 | {8} | {2} | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| 119 | 18800 | `private.sponsor_communications` (18789) | sponsor_communications_pkey | p | 18789 | 0 | {1} | — | yes | PRIMARY KEY (id) |
| 120 | 18806 | `private.sponsor_communications` (18789) | sponsor_communications_updated_by_fkey | f | 18789 | 16495 | {9} | {2} | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |

- All ten rows are validated, non-deferrable, non-deferred, local and have zero inheritance count. FK/PK rows have `connoinherit=true`; CHECK rows false.
- OIDs are cluster-local; reconcile qualified identities and exact definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
