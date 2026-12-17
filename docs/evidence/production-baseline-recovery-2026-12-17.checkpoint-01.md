# Production baseline recovery — Supabase read-only checkpoint

Date: 2026-12-17
Project: Timau Union FC
Project ref: owvvimydkjsjlrmnzvdi
Branch: feat/creator-workspace-supabase-foundation

## Read-only provenance observations

- Supabase project status: ACTIVE_HEALTHY.
- Supabase-reported database engine: PostgreSQL 17.11.0.003.
- SQL `current_setting('server_version')`: `17.11`.
- SQL `current_setting('server_version_num')`: `170011`.
- Database name returned by SQL: `postgres`.

## Constraint counts observed directly from pg_constraint

All schemas: 777.
Non-system schemas (excluding pg_catalog and information_schema): 665.
`public`: 270.
`private`: 247.
`public` + `private`: 517.

Other non-system schema counts:
- auth: 110
- cron: 3
- net: 1
- realtime: 5
- storage: 26
- supabase_migrations: 2
- vault: 1

The 517 count is exactly the combined current `public` and `private` constraint count. It is not the total count across all non-system schemas (665), nor the total catalog count (777). Scope must remain explicit in all reconciliation work.

## Storage search

A read-only query of `storage.objects` for object names containing schema, dump, backup, export, manifest, sha256, checksum, or baseline returned no matching objects.

Buckets listed by `storage.buckets`:
- blog-article-images
- club-financial-receipts
- club-news-posters
- fans-gallery
- homepage-hero
- secretary-official-documents
- secretary-restricted-documents
- shop-product-artwork
- shop-product-images
- sponsor-agreements
- sponsor-mockups
- sponsor-public-mockups

No protected schema-only dump or checksum manifest was located in Supabase Storage by this search. This does not prove no export exists elsewhere (for example, outside Storage or in a protected backup facility).

## Evidence limitations

- Live catalog reads can recover current definitions, catalog OIDs, relation references, and flags accessible to the connected SQL role.
- A standard schema-only `pg_dump` SQL file does not, by itself, preserve PostgreSQL catalog OIDs as stable identifiers. Exact OID provenance therefore requires a separately captured catalog manifest from the same database snapshot.
- The protected ownership/privileges export has not been located or verified.
- This checkpoint is not a checksum-verified database export and is not a completed 517-record reconciliation.

## Safeguards

Read-only SQL only. No DDL, DML, grants, revokes, or production configuration changes were performed.
PR #1 remains Draft. Release remains NO-GO.
Constraint extraction sequence remains closed at 517. No new catalog class is started by this checkpoint.
