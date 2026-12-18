# KP2 isolated PostgreSQL 17.11 schema rehearsal

## Purpose and boundary

This workflow is an alternative credential-free CI rehearsal. A push to the
KREATIVE POD v2 branch starts two disposable PostgreSQL 17.11 service
containers: one synthetic source and one independent restore target. It uses
only generated fixture data and hard-coded throwaway container credentials.

It does **not** connect to the Timau Union FC production project, the Union
test project, Supabase, Paystack, or any external database. It performs no
production writes and does not modify the existing club shop.

## What the test proves

- The PostgreSQL 17.11 client can create a custom-format schema-only archive.
- The archive restores into a separate PostgreSQL 17.11 database.
- A manifest of fixture schemas, relations, routines, enum labels, triggers
  and RLS policies matches after restore.
- Schema-only restore does not copy the two synthetic source rows.
- SHA-256 verification accepts the original archive and rejects a deliberately
  modified copy.
- The workflow uploads logs, manifests, TOC, checksums and non-secret metadata.

## What it does not prove

This is not a production export or a Supabase recovery certification. It does
not test production ACLs, role memberships, Supabase-managed schemas,
extensions, Auth, Storage, Vault, cron/net state, project settings, secrets,
external integrations, or real production dependencies. It does not replace
the protected read-only export workflow
(`.github/workflows/kp2-schema-export-restore.yml`) and cannot authorize
migration, rollback, reapplication, checkout or payouts.

## Acceptance

A passing run is evidence only for this synthetic PostgreSQL archive/restore
path. A failed run must be diagnosed from its uploaded artifacts and job logs.
Production remains read-only and all marketplace release gates remain closed.
