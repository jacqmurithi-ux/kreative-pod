# Fresh live catalog baseline — 2026-12-17

Project: Timau Union FC
Project ref: owvvimydkjsjlrmnzvdi
Repository: jacqmurithi-ux/kreative-pod
Branch: feat/creator-workspace-supabase-foundation

## Purpose and scope

This is a fresh read-only observation of the live PostgreSQL catalog, created because the Supabase Free plan does not provide the paid-plan automatic backup facility. It is not a recovered historical backup, not a schema-only pg_dump, and not a SHA-256-verified export.

The original 517-record constraint evidence sequence is preserved and closed. No new constraint batches are created by this checkpoint.

## Live server observation

A direct SQL read returned:

- database: postgres
- server_version: 17.11
- server_version_num: 170011
- Supabase project engine: PostgreSQL 17.11.0.003
- snapshot transaction time for the aggregate catalog observation: 2026-12-17 06:42:16.934027+00 UTC
- scope: constraints attached to relations in public and private

The same aggregate read returned:

- public constraints: 270
- private constraints: 247
- combined scoped constraints: 517
- ordered catalog diagnostic fingerprint (MD5): 5205a66e0592db6b778f00010722bd70

The MD5 value is a diagnostic fingerprint of the ordered live catalog projection; it is not a cryptographic integrity manifest and must not be represented as SHA-256.

## Existing evidence reconciliation — first pass

All 52 original files were fetched from the repository branch: batches 001–051 and terminal batch 052. Their Markdown record tables contain exactly 517 ordinal rows, covering ordinals 1–517 without gaps. The 517 recorded constraint OIDs are unique.

A live catalog membership query compared the saved OID set with pg_constraint rows attached to public/private relations and returned:

- expected unique saved OIDs: 517
- matched live OIDs: 517
- missing live OIDs: 0
- current scoped constraints: 517

This establishes OID membership/count agreement for the live read. It does NOT yet establish full row-definition equivalence, historical snapshot identity, or equivalence to a schema-only dump. OIDs are cluster-local identifiers and are not a substitute for matching qualified names, relation identities, flags, key columns, referenced relations, and definitions.

## Outstanding baseline requirements

1. Capture a client-side PostgreSQL 17.11 schema-only export with provenance and calculate SHA-256 over the actual downloaded bytes.
2. Capture a same-snapshot catalog manifest with exact constraint OIDs, qualified relation and constraint names, relation OIDs, conkey/confkey, flags, and pg_get_constraintdef output.
3. Perform field-by-field comparison of all 517 saved records against that manifest; report differences rather than silently normalizing them.
4. Capture ownership, ACLs, default ACLs, role memberships and effective privileges using a protected export path.
5. Reconcile the full schema export and evidence set, including extensions and dependencies, before release assessment.

The connected Supabase SQL interface can query live catalog data but does not itself provide a local pg_dump binary or deliver a downloadable schema-only dump. No protected export or ownership/privileges export has been verified in this session.

## Safeguards

Read-only SQL only. No DDL, DML, grants, revokes, restores, or production configuration changes were performed.
The original 517 constraint evidence files were not modified.
PR #1 remains Draft. Release remains NO-GO.
