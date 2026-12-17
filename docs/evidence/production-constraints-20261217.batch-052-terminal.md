# Production constraint evidence — terminal batch 052 (constraint ordinals 511–517)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Terminal inventory scope: constraints attached to relations in schemas `public` and `private`.
- Deterministic ordering: schema name, relation name, constraint name, constraint OID.
- Catalog source: `pg_constraint`, `pg_class`, `pg_namespace`; definitions from `pg_get_constraintdef(oid, true)`.
- Live inventory count: 517. This is the terminal batch; ordinals 518–520 do not exist in this scoped catalog snapshot.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 511 | 21261 | `public.sponsor_page_content` (21251) | sponsor_page_content_updated_by_fkey | f | 21251 | 16495 | {4} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |
| 512 | 21170 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_check | c | 21160 | 0 | {3,4} | — | yes | no | no | yes | 0 | no | CHECK (fan_offer_enabled = false OR char_length(btrim(fan_offer_text)) > 0) |
| 513 | 21168 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_fan_offer_text_check | c | 21160 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (char_length(fan_offer_text) <= 1000) |
| 514 | 21174 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_pkey | p | 21160 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (sponsor_record_id) |
| 515 | 21169 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_public_description_check | c | 21160 | 0 | {5} | — | yes | no | no | yes | 0 | no | CHECK (char_length(public_description) <= 3000) |
| 516 | 21175 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_sponsor_record_id_fkey | f | 21160 | 17887 | {1} | {1} | yes | no | no | yes | 0 | yes | FOREIGN KEY (sponsor_record_id) REFERENCES private.club_records(id) ON DELETE CASCADE |
| 517 | 21180 | `public.sponsor_public_settings` (21160) | sponsor_public_settings_updated_by_fkey | f | 21160 | 16495 | {7} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) |

- All seven records are validated, non-deferrable and not initially deferred; all are local with inheritance count zero. Per-row no-inherit flags are recorded above.
- Reconciled against the live scoped catalog count of 517; this closes the deterministic sequence at ordinal 517.
- OIDs are cluster-local and must be reconciled with the protected PostgreSQL 17.11 schema-only export before release.
- Read-only evidence only. No production writes, grants, revokes, or candidate migrations.
