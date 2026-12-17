# KREATIVE POD live-catalog reconciliation v1.0

**Disposition: INCOMPLETE — RELEASE NO-GO.** Consolidated review of the existing PR #1 Git evidence and frontend/backend source. This report does not authorize production changes.

- Repository: jacqmurithi-ux/kreative-pod
- Evidence branch: feat/creator-workspace-supabase-foundation
- Source head: 6860268b27d1063f6e8d3f6d0a92871ad7a2b6f4
- Supabase project: owvvimydkjsjlrmnzvdi
- PostgreSQL: 17.11 (`server_version_num=170011`)
- Fresh catalog snapshot cited: 2026-12-17 06:42:16.934027+00 UTC
- Production remained read-only; no production query, DDL, DML, grants, revokes, Auth/Storage work, deployment, or migration was performed for this report.

## 1. Constraint reconciliation — actual result

The original saved evidence consists of batches 001–051 plus terminal batch 052, covering ordinals 1–517. The fresh checkpoint reports 517 unique saved OIDs, 517 live OID matches, zero missing OIDs, and 517 current constraints attached to `public` and `private` relations (270 public, 247 private).

**This is OID membership/count reconciliation, not full field-by-field equality.** The original sequence is ordered by schema, relation name, constraint name, OID. The two additional live recovery files (records 001–020) are ordered by constraint schema and OID. Their ordinal positions cannot be joined directly to the original sequence. The fresh checkpoint does not contain a same-snapshot, 517-row live field manifest. Therefore the complete 517-row comparison of qualified relation/name, relation OIDs, referenced relation OIDs, supporting index, key attnums, validation/deferral/inheritance flags, and `pg_get_constraintdef` is **NOT COMPLETE**. No 517/517 field-match claim is made.

The existing evidence cannot support that full comparison without the missing same-snapshot live manifest or protected schema-only export. Since the instruction prohibits new production queries to recreate evidence, this is recorded as a blocker, not papered over.

## 2. Backend catalog and schema findings

- PostgreSQL scope matters: the entire database has 777 constraints; the `public`+`private` subset is 517. Other schemas are outside the saved 517-record sequence.
- Live marketplace administrator relation is `private.kp_marketplace_admins`, not `public.kp_marketplace_admins`.
- Live stock authority is variant-level: `public.kp_product_variants` plus `public.kp_variant_inventory`. `private.kp_inventory_events` is a separate event/audit relation. No `public.kp_inventory` relation appears in the bounded relation inventory.
- Existing `shop_*` relations, `club-shop` Edge Function, Paystack and historical club-shop records are separate and must remain untouched.
- `private.shop_checkout_rate_limits` is recorded with RLS disabled. This is a legacy advisory, not authorization to change it.
- Bounded relation inventory: 20 `kp_*`/`shop_*` relations, all owned by postgres; all except the checkout rate-limit relation reported RLS enabled; none reported FORCE RLS.
- Dependency summary records bounded counts: 16 marketplace FKs, 13 legacy-shop FKs, 7 non-internal triggers, 9 identity-sequence dependencies in inspected scope, 55 relation row types. It explicitly labels the dependency graph partial. Catalog dependencies do not expose every PL/pgSQL body reference.
- Seven extensions are recorded: pg_cron 1.6.4, pg_net 0.20.4, pg_stat_statements 1.11, pgcrypto 1.3, plpgsql 1.0, supabase_vault 0.3.1, uuid-ossp 1.1. Direct extension-member counts exist; transitive/runtime dependencies and extension configuration are not fully covered.

## 3. Roles, privileges and ownership

- Role attributes: 20 named roles, bounded capture. Not a complete role census.
- Memberships: 24 direct membership edges with admin/inherit/set options. Not transitive closure.
- Relation ACLs: 20 bounded marketplace/shop relations, raw ACL plus selected effective SELECT/INSERT checks for anon, authenticated, service_role. Not all schemas, sequences, columns, routines, or effective privilege paths.
- Default ACLs: 27 rows, raw ACLs preserved. These apply to future objects; they do not describe existing object ACLs.
- Material role flags: supabase_admin SUPERUSER; postgres has CREATEROLE, CREATEDB, LOGIN, REPLICATION, BYPASSRLS; service_role, supabase_etl_admin, supabase_read_only_user have BYPASSRLS in the captured list.
- Ownership is only partly covered by the bounded relation inventory. No protected ownership/privileges-preserving schema-only export has been located or verified. Effective privileges across schema USAGE, object/column/sequence/routine grants, memberships, defaults and SECURITY DEFINER paths remain unproven.

## 4. Routine, trigger and dependency reconciliation

Live routine inventory: 166 total (58 private, 108 public). Saved coverage arithmetic: 19 five-row pages = 95; batches 021–034 = 70; batch 035 = 1; total 166. The anomalous batch-020 file returned six rows despite LIMIT 5 and is excluded. This is coverage reconciliation, not byte-for-byte comparison of all definitions to a protected dump.

Nine routine ACL batches and eight routine dependency batches exist. They are bounded evidence sets; this report does not claim a complete effective EXECUTE matrix or complete transitive dependency closure. Existing trigger, index, FK, relation dependency and extension evidence must be read together with their stated scope limits.

## 5. Frontend ↔ backend reconciliation

### Confirmed inventory defect
At the reviewed source head, `creator/dashboard.js` directly queries `public.kp_inventory` for `product_id, quantity_on_hand, quantity_reserved`, keyed by product ID. The production catalog inventory instead identifies `public.kp_variant_inventory`, keyed by `variant_id` and related to `public.kp_product_variants`. The Edge Function marketplace discovery code already reads `kp_variant_inventory` using variant IDs.

This is a confirmed browser/backend contract mismatch. It can make stock unavailable or cause the direct query to fail. Correct design is variant-aware: fetch product variants, read inventory by variant ID, then aggregate available stock for product-level display where appropriate. Do not create a duplicate product-level `kp_inventory` table to satisfy the browser's obsolete query.

### Admin schema mismatch
An early foundation SQL file creates `public.kp_marketplace_admins`; live production evidence names `private.kp_marketplace_admins`. Do not create a duplicate public table. Every SQL/RPC/function reference must use the verified schema and verified columns/permissions.

### Product contract
Frontend/Edge Function code uses `price_kes`. Early foundation SQL declares `currency`, but production evidence has not confirmed a `kp_products.currency` column. Do not assume it exists. No protected full schema export is available to certify all candidate columns.

### Creator workspace read API
The browser invokes `kp_get_creator_workspace`; creator financial/performance modules depend on its returned JSON shape and role gating. Browser code displays restricted/unavailable states rather than inventing financial values. Before release, the RPC signature/JSON contract, membership derivation, SECURITY DEFINER owner/search_path, grants and RLS must be reconciled against exact SQL and production evidence. Catalog records do not prove Supabase Auth, PostgREST, Storage or Edge Function runtime behavior.

### Deployment boundary
Release manifest says production has no `kp_*` marketplace tables and no deployed `kp-marketplace` function. Disposable PostgreSQL CI does not emulate Supabase platform services, secrets, production ACLs or Paystack. Existing club-shop/Auth/payment history must remain isolated.

## 6. Release blockers

1. Protected schema-only PostgreSQL 17.11 export with provenance and SHA-256 is absent.
2. Same-snapshot full live constraint manifest for all 517 rows is absent; field-by-field comparison is therefore incomplete.
3. Complete ownership and effective-privilege closure is absent.
4. Full 166-routine definition/ACL comparison to protected export is absent.
5. Complete transitive/runtime dependency graph is absent.
6. Frontend product inventory read is not aligned with variant-level inventory; public/private admin schema qualification also needs final SQL consistency.
7. Supabase Auth/PostgREST/Storage/Edge runtime validation and full payout/operations workflows remain release-manifest blockers.

## 7. SHA-256 checksums

Computed over the exact UTF-8 text returned by GitHub for each file at source head 6860268b27d1063f6e8d3f6d0a92871ad7a2b6f4. The implementation was validated against standard SHA-256 known vectors (`abc`, empty string, UTF-8 `é`). These are repository-evidence checksums, not a database dump checksum. Git blob IDs are SHA-1 and are not represented as SHA-256.

| Source file | UTF-8 bytes | SHA-256 |
|---|---:|---|
| `docs/evidence/fresh-live-catalog-baseline-2026-12-17.md` | 3484 | `a96fbfdf709d027022b456f669f082765565dda9a93e506e90ed9b97eef86d79` |
| `docs/evidence/production-role-attributes-20261217.md` | 3419 | `3fbc56f6919dac78c6741d52424086b4783ef1c471ddb89ec999e91f32b55072` |
| `docs/evidence/production-role-memberships-20261217.md` | 2878 | `8089eacc83b282a3b76e1843973dbf2ffaf244b445ca9a5a80e0e969665a3148` |
| `docs/evidence/production-routine-inventory-reconciliation-20261217.md` | 3819 | `b11314a987e7ff27bb9b9a2f755dd0751026477ecf54e4f8d9f2d1919a93c692` |
| `creator/dashboard.js` | 23810 | `7f356b030caa787212e4adde3cb16451682bd15ebb49d26e6c2baa32119fa5b0` |
| `supabase/functions/kp-marketplace/index.ts` | 47730 | `4d118fe8231c68bf2fc3e1ed947b728f0090cdb7471728e0c71c63a9d50c0637` |

The 52 original constraint evidence files and remaining role/ACL/dependency/routine/extension evidence are preserved unchanged in PR #1. This v1.0 checksum table covers the key baseline, security, routine, frontend and Edge Function source files listed above; it does not claim to hash every file in the branch or a raw database export.

## 8. Final disposition

PR #1 remains Draft; PR #9 remains Draft. Production remains read-only. No migrations, grants, revokes, Auth/Storage changes, deployments, test accounts, or club-shop changes. **RELEASE NO-GO.** This is the consolidated reconciliation record and explicitly records the unresolved full-field constraint comparison rather than claiming a false pass.
