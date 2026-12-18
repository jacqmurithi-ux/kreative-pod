# Production catalog baseline capture contract — 2026-12-18

Status: NOT CAPTURED / NOT RESTORE-READY. This document defines the acceptance contract; it is not production evidence.

Target: Supabase project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.
Capture mode: client-side, read-only PostgreSQL session using an explicitly authorized read-only identity. No SQL writes, role changes, grants, migrations, or replay on production.

## Required capture package

Preserve raw, unmodified, lossless query output as UTF-8 JSONL (one catalog record per line) or equivalent deterministic text. Do not rely on connector previews, bounded samples, summaries, or copied excerpts. Every category must include its query text, query SHA-256, row count, server version, capture timestamp, and a deterministic ordering key. A category is incomplete if any query fails, any result is truncated, or observed row counts do not match independently queried counts.

1. Server and database identity: exact server_version, server_version_num, database name/owner/ACL, encoding, collation/ctype, relevant settings, installed extension versions.
2. Roles: all role attributes (including superuser, inherit, create-role/db, login, replication, bypass-RLS, connection limit, validity), memberships including admin/inherit/set options and grantors; distinguish pre-existing platform roles from application roles.
3. Schemas and types: namespaces, owners, ACLs, domains, enums, composites, ranges, collations, operators/opclasses/opfamilies, languages, casts, and their definitions/ownership/dependencies.
4. Relations and columns: every in-scope relation kind, persistence, partition/inheritance metadata, owner, reloptions, replica identity, row security/force-RLS, exact ordered columns, formatted types, typmods, nullability, identity/generated attributes, collation, defaults, storage/compression/statistics settings.
5. Constraints and indexes: exact constraint definitions and validation/deferrability state; exact index definitions including expressions, predicates, included columns, access method, opclasses, collations, sort/null options, validity/readiness, and replica identity membership.
6. Views and routines: exact view/materialized-view definitions and options; routine identity/signature, language, source/body, volatility, strictness, parallel safety, security-definer/invoker, config/search_path, owner, ACL, argument/default/return types, aggregate/window metadata.
7. RLS and policies: enabled/forced state per relation; exact policy name, command, permissive/restrictive mode, role list, USING and WITH CHECK expressions.
8. Triggers and rules: all user and internal trigger records, exact pg_get_triggerdef, enabled state, transition tables, constraint/deferred flags, referenced function identity and definition; rewrite rules.
9. ACLs: exact owner and grantor identities for database, schema, relation, column, sequence, routine, type, language and other supported objects; raw ACL plus expanded privilege/grant-option rows; all default ACLs, including global and per-schema scopes.
10. Extensions and event triggers: extension name/version/schema/owner/config dump state and complete extension-owned object membership; event-trigger name/event/tags/function/owner/enabled state and function dependency closure.
11. Dependencies: complete pg_depend edges in BOTH directions for every captured object, preserving classid/objid/objsubid/refclassid/refobjid/refobjsubid/deptype plus resolved identity for each endpoint. Include dependencies involving relations, columns, routines, types, operators, collations, schemas, extensions, triggers, policies, constraints, defaults, event triggers and platform-owned objects. No marketplace-name-only root filter.
12. Sequences, partitions, publications/subscriptions and other cluster/database objects required by the actual captured dependency closure. Unsupported classes must be explicitly enumerated and block restore; never silently omit them.

## Integrity manifest

For each artifact, record relative path, byte length, SHA-256, category, query SHA-256, row count, and capture metadata. Include hashes for raw query files, raw result files, normalized snapshot, dependency edge set, exporter input, generated DDL, restore logs, source/restored inventories, reconciliation report, and final manifest. Generate a top-level SHA256SUMS over every package file except the checksum file itself; independently verify it after download and after restore.

## Restore acceptance

- Restore only into a separate, disposable Supabase PostgreSQL 17.11 instance, never the production project.
- Use a dependency-ordered, fail-closed renderer. Any unsupported object, missing role/extension, unresolved dependency, privilege/grantor mismatch, or omitted catalog record blocks execution.
- Reconcile source and restored normalized catalogs across every captured category, including both dependency directions, exact definitions, ownership, ACL/grantors, role memberships/options, RLS/policies, triggers, extensions and event triggers.
- Require zero unexplained differences, zero unaccounted source records, and verified SHA-256 manifests for the entire chain.
- Publish the raw evidence bundle and reproducible run logs. A passing synthetic fixture is not production-baseline evidence.

## Known gaps at this revision

Existing production evidence is fragmented. The dependency probe is explicitly incomplete and truncated; relation/column/constraint evidence is summarized rather than verbatim; extension inventory is aggregate/partial; role membership evidence is sampled. No complete production catalog snapshot or full-package SHA-256 manifest currently exists.

Release state remains NO-GO. No production export/replay, PR merge, or marketplace cutover is authorized by this capture contract.
