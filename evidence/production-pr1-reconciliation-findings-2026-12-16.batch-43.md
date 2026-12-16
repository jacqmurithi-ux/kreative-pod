# PR #1 production-baseline reconciliation findings — batch 43

- Repository: `jacqmurithi-ux/kreative-pod`
- PR: #1, `feat/creator-workspace-supabase-foundation` → `main`
- PR head: `434decc34165ceefff450197c2dff795c5145b72`
- PR state at inspection: OPEN, DRAFT, not merged.
- Target production: Timau Union FC Supabase `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.
- Method: read-only GitHub PR/file fetches and read-only production catalogue inspection.
- This is a scoped reconciliation of concrete mismatches found. It is not a complete object-by-object reconciliation of all 55 PR files.

## 1. Confirmed candidate-vs-production conflicts

### 1.1 Marketplace administrator relation schema mismatch

Candidate file: `docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql`

- Candidate line 45: `CREATE TABLE IF NOT EXISTS public.kp_marketplace_admins (...)`
- Candidate lines 285, 436, 498 reference `public.kp_marketplace_admins`.
- Live production relation is `private.kp_marketplace_admins`; it was captured in prior relation evidence and reconfirmed by current production metadata.

**Finding:** candidate targets the wrong schema. `IF NOT EXISTS` does not reconcile or move the live private relation. Candidate references cannot be treated as equivalent to the production object. This is a release blocker.

### 1.2 Already-deployed foundation relations are replayed by candidate

Candidate creates the following with `CREATE TABLE IF NOT EXISTS`:
- line 23: `public.kp_creators`
- line 33: `public.kp_creator_members`
- line 45: `public.kp_marketplace_admins`
- line 61: `public.kp_products`
- line 82: `public.kp_product_variants`
- line 96: `public.kp_variant_inventory`

Live production already contains the deployed creator, product, variant and variant-inventory foundation relations. Their actual definitions, constraints, indexes, RLS, ACLs and triggers are not interchangeable with candidate declarations. A successful `IF NOT EXISTS` replay would not alter them to match the candidate, while subsequent statements can still make incompatible assumptions.

**Finding:** release delta must be separated into existing deployed foundation objects and genuinely new objects. Do not replay these declarations as though they create/normalize the production baseline.

### 1.3 Product currency assumption conflicts with live schema

Candidate product declaration at line 69 adds `currency text NOT NULL DEFAULT 'KES' CHECK (currency = 'KES')`; candidate later references currency in lines 120, 172, 463, 476 and 487.

Live `public.kp_products` has `price_kes bigint` and does not have a `currency` column in the captured production definition.

**Finding:** currency cannot be assumed or referenced as an existing production field. Candidate must be reconciled to `price_kes` and actual live columns without adding a speculative column.

### 1.4 Inventory event relation schema mismatch

Candidate foundation declares `public.kp_inventory_events` at line 103. Live production has `private.kp_inventory_events` (captured in relation evidence and reconfirmed in current metadata).

**Finding:** candidate event relation schema and live relation schema differ. Do not create a second public event ledger or silently redirect the live private relation.

### 1.5 Variant inventory is already deployed and authoritative

Production has:
- `public.kp_product_variants`
- `public.kp_variant_inventory` with `variant_id`, `quantity_on_hand`, `quantity_reserved`, `updated_at`
- enabled trigger `kp_variant_inventory_initialize` after insert on variants, calling `private.kp_initialize_variant_inventory()`.

Candidate declarations and subsequent statements must preserve this exact variant-level model, existing rows, FK, trigger, indexes and ACLs. Do not introduce aggregate product-level inventory.

## 2. Candidate include-manifest contamination

The current `supabase/review/20261215_kp_marketplace_single_release.candidate.sql` is a psql include manifest, not a single transactional migration. It includes both:

- `20261215_kp_legacy_shop_archive_import.review.sql`
- `20261215_kp_legacy_shop_materializer.review.sql`

The legacy archive/import and materializer are separate migration workstreams and must not be mixed into the release delta. They need independent verification, source snapshots, reconciliation and rollback planning. The existing Timau Union FC checkout and source history remain untouched.

## 3. CI is not a production-baseline replay

PR workflow `.github/workflows/kp-database-tests.yml`:
- bootstraps Supabase-compatible test roles in a fresh disposable PostgreSQL database;
- applies candidate foundation/addendum and component SQL to that clean database;
- separately applies the candidate include manifest to another clean disposable database;
- tests PostgreSQL 16 and 17.11.

This is useful component CI, but it does not reconstruct or replay the actual Timau Union FC PostgreSQL 17.11 production baseline. It therefore cannot prove that the candidate is safe against the deployed relation definitions, policies, grants, triggers, role memberships or existing shop data.

PR #1 description itself states the candidate is not the final consolidated single-transaction migration and that CI does not test live Supabase Auth/PostgREST, Storage, Paystack, production grants/data, or full payment/fulfilment flows.

## 4. Current production evidence saved in this branch

The following batches were saved and fetched back from GitHub:
- Batch 34: raw default ACLs.
- Batch 35: extension-owned object counts.
- Batch 36: seven marketplace function definitions.
- Batch 37: 16 marketplace RLS policy expressions.
- Batch 38: 11 extension-owned pg_class objects.
- Batch 39: 24 extension-owned pg_type objects.
- Batch 40: direct marketplace dependency-class counts.
- Batch 41: one non-internal marketplace trigger definition.
- Batch 42: reverse dependency-class counts.

These are evidence batches, not a complete schema export. Extension-owned pg_proc counts reconcile to 76 functions across seven extensions; the detailed per-function inventory still needs a saved, untruncated object manifest. Extension ownership for pg_class and pg_type has been reconciled to 11 and 24 objects respectively.

## 5. Schema export limitation

The connected Supabase tools expose SQL query execution and table metadata, but no `pg_dump` or downloadable schema-only dump action was available in this session. The verbose table-list result exceeded the tool output budget and was truncated; it is not a substitute for a reconstructable export.

A real schema-only export must be generated client-side using an authorized PostgreSQL connection and PostgreSQL 17.11-compatible `pg_dump --schema-only`, with sensitive connection strings excluded from evidence. Then the exact export bytes must be persisted, fetched back and hashed. No server-side filesystem or OS command was attempted through SQL.

## 6. Separate existing security advisory

The Supabase table metadata response flagged `private.shop_checkout_rate_limits` as having RLS disabled. This is an existing checkout-related security advisory, not a KREATIVE POD migration change. No change was made. It must be assessed separately with the owner because enabling RLS without a reviewed policy could break existing checkout behavior. The existing user instruction not to change this table solely for dashboard work remains respected.

## 7. Required next gates

1. Complete bounded object-level extension `pg_proc` inventory and all remaining extension catalogue classes, including empty-result captures.
2. Complete exact object-level forward and reverse dependency edges, including constraints, defaults, indexes, policies, triggers, types and extension ownership.
3. Capture exact marketplace relation/column definitions, constraints, indexes, policies, ACLs, function definitions/ACLs/configuration and role membership closure into a reconstructable export.
4. Obtain a PostgreSQL 17.11 schema-only dump through an authorized client-side export path; fetch back and verify actual bytes.
5. Reconcile every candidate SQL file and include against the exact live baseline; remove already-deployed foundation replay, fix private/public references and exclude legacy archive/materializer from the release package.
6. Build a forward-only delta, replay it against the reconstructed production baseline on PostgreSQL 17.11, then run integration tests.
7. Calculate SHA-256 from actual exported and candidate files and independently verify the manifest.

No production writes, candidate SQL edits, administrator provisioning, merges or deployments were performed by this capture.
