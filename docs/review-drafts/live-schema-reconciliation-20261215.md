# PR #1 live-schema reconciliation — 15 December 2026

Status: **REQUEST CHANGES — NOT SAFE TO MERGE OR APPLY**  
Target: Supabase project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11  
PR: https://github.com/jacqmurithi-ux/kreative-pod/pull/1  
Inspected PR head: `9247439f64c3695eb561add81ba0ac880bb40617`

This report records verified live-catalogue comparisons and concrete blockers. It does not claim a complete semantic audit of every statement in every review SQL file. No production DDL/DML was run.

## 1. Live foundation confirmed

Production currently contains seven public `kp_*` tables:

- `kp_creators`
- `kp_creator_members`
- `kp_creator_applications`
- `kp_categories`
- `kp_products`
- `kp_product_variants`
- `kp_variant_inventory`

The live marketplace foundation has 47 constraints, 19 indexes, 16 RLS policies, one non-internal trigger and seven `private.kp_*` functions. All seven tables have RLS enabled; FORCE ROW LEVEL SECURITY is not enabled. Existing variant inventory is keyed by `variant_id`, with stock and reserved quantities in `kp_variant_inventory`. Product variants reference both product and creator through the composite FK `(product_id, creator_id) -> kp_products(id, creator_id)`.

The existing creator/member records and IDs must be preserved. No duplicate Timau seller, membership or administrator is to be inserted as part of schema reconciliation.

## 2. Confirmed hard incompatibilities in PR #1

### A. Product-level inventory is not the production model

The PR #1 foundation candidate defines `public.kp_inventory(product_id, quantity_on_hand, quantity_reserved)` and `kp_inventory_events(product_id,...)`. The typed legacy materializer writes this product-level inventory. The operations kernel's checkout, reservation expiry, payment verification and inventory event logic also reference `kp_inventory` and product IDs.

Production instead has `kp_product_variants` and `kp_variant_inventory(variant_id, quantity_on_hand, quantity_reserved)`; no live `kp_inventory` table exists.

**Required correction:** do not create a second product-level inventory authority. Checkout line items, reservations, inventory events and stock movements must reference variant IDs, preserve the composite product/creator ownership invariant, and lock/update `kp_variant_inventory` rows atomically. Legacy products with no explicit options need a deterministic default variant. Product stock must be reconciled to the sum of variant balances, with reserved quantities and every legacy stock movement accounted for. The migration must fail closed on arithmetic mismatch.

### B. Variant-aware product model must be used consistently

The live product variant has `sku`, `size_label`, `color_label`, `attributes jsonb`, and optional `price_override_kes`. PR #1's order item schema and operations kernel assume a product ID and SKU snapshot, but do not consistently bind the selected variant, variant attributes, variant price and inventory reservation.

**Required correction:** snapshot product ID, variant ID, creator ID, SKU, selected attributes, unit price and currency on each order line. Add composite foreign keys so variant, product and creator cannot be mixed across sellers. A client-supplied price or creator ID must never be authoritative.

### C. Existing foundation objects cannot be recreated or replaced blindly

The live tables have deployed constraints, indexes, policies, grants and functions. PR #1's consolidated candidate is an initial foundation script, not a delta migration. Its `CREATE TABLE IF NOT EXISTS` statements do not reconcile incompatible existing objects; later statements assume its own columns and product-level inventory.

**Required correction:** build a forward-only delta against the actual live schema. Do not replay or redefine the seven existing foundation tables, existing creator review RPCs, membership functions or policies unless a separately justified, exact alteration is tested. Include explicit preflight assertions on required columns, constraint definitions and object ownership. Fail before any writes if the live schema differs from the reviewed baseline.

## 3. Security review — verified observations and remaining work

- Existing live `private.kp_*` security-definer functions are owned by `postgres` and use an empty `search_path`. Their ACLs grant execute to `authenticated` for several helpers and application/product review functions. Empty search path is positive hardening, but each function's caller authorization and callable surface still require line-by-line review.
- Existing marketplace tables have RLS enabled, but not FORCE RLS. Table grants are separate from RLS; the live catalogue shows direct `SELECT` grants to `anon` and `authenticated` on some public catalogue tables. Candidate grants/policies must be reconciled against these deployed permissions, not treated as if all grants are absent.
- The candidate foundation's private helper and function grants must not overwrite existing ACLs without an explicit intended-grant matrix.
- Every candidate security-definer function needs an inventory row: owner, fixed search path, execute ACL, auth identity source, role/membership check, input validation, row-locking and affected objects. Revoke default PUBLIC execute explicitly where appropriate.
- Each RLS policy needs a table/command/role/USING/WITH CHECK comparison. Test both SQL grants and RLS with real JWT claims in an isolated Supabase-compatible environment.
- Review trigger definitions and trigger-function owners, including whether any existing trigger fires on candidate writes. Do not drop or replace deployed triggers as a side effect.

This report does not certify every candidate FK, index, trigger, policy or function as safe. Those remain release gates until the exact candidate is parsed and tested against a production-schema clone.

## 4. Legacy archive/import requirements

The archive and materializer SQL is still review-only. Before any import:

- Keep the source shop tables, original IDs, timestamps, image references/options, order-line personalisation, stock movements, fulfilment events and payment provider payloads in an immutable archive.
- Map each legacy product to the existing Timau creator ID and one or more deterministic variant IDs; do not create a duplicate creator.
- Import products as `pending_review`, never auto-publish.
- Preserve historical payments as evidence only. Do not replay webhooks, create new earnings/ledger entries, or deduct stock a second time.
- Reconcile source stock against all movement records and the target sum of variant inventory.
- Link customer history only after an authenticated user has a confirmed email matching the archived email exactly; otherwise keep the record private and unlinked.
- Keep club donations separate from sales.

## 5. Required CI and release evidence

The existing CI runs against disposable PostgreSQL 16 and 17.11 with lightweight Supabase role/Auth fixtures. This is useful SQL/test evidence but is not a complete Supabase clone and does not test production Auth/PostgREST, Storage API, Edge Function secrets/runtime, Paystack, Cloudflare Turnstile or production grants/advisors.

Before production approval, CI must apply the **exact final forward-only delta migration** to a disposable clone of the live baseline and test:

1. all FK/check/unique constraints and supporting indexes;
2. every trigger and trigger function;
3. RLS policy behavior and SQL grants for anon/authenticated/service_role;
4. every SECURITY DEFINER function's ACL, owner, search path and authorization boundary;
5. two-creator isolation and cross-creator/variant IDOR;
6. concurrent reservations, stock exhaustion, expiry/release and payment success/failure;
7. duplicate/retried Paystack events and exactly-once inventory/ledger effects;
8. customer order history and verified-email linking;
9. fulfilment, delivery/collection evidence, refund/dispute holds and payout eligibility;
10. interrupted import rollback, repeated import, source/target hash manifest and rollback/cutover rehearsal.

Publish the exact migration file SHA-256 and post-deployment verification plan only after CI passes against those exact bytes.

## 6. Explicit production boundary

No production migration, data import, product publication, administrator provisioning, Paystack change or old-shop cutover is authorized by this report. Keep the existing Timau Union FC checkout live until the replacement marketplace passes end-to-end tests and the cutover is separately approved.

The known `private.shop_checkout_rate_limits` RLS-disabled advisory remains a separate legacy-shop remediation. Do not auto-enable RLS or change the old checkout as part of this PR.


## 7. Variant-aware implementation and CI evidence — 15 December 2026

The following review-branch corrections are now committed:

- Removed the competing product-level `kp_inventory` table from the foundation candidate. The candidate models `kp_product_variants` and `kp_variant_inventory` and applies explicit variant catalogue/inventory RLS policies.
- `kp_inventory_events`, order lines and checkout reservations now reference `variant_id`. Order lines snapshot SKU and variant attributes and enforce the composite variant/product/creator FK.
- Checkout accepts explicit `product_id` + `variant_id` + quantity, verifies that the pair matches the deployed variant, locks the product and variant rows, and uses the variant price override when present.
- Payment settlement, failed-payment release and reservation expiry mutate only the matching variant inventory row. A late verified payment without a complete active reservation set is rejected for manual reconciliation; refund/dispute events require a verified order.
- The legacy materializer creates a deterministic default variant and variant-inventory row. Where legacy size/color options exist without trustworthy per-option stock allocation, the imported aggregate stock is marked unallocated and cannot be sold until reviewed. Historical order-line size/color details remain snapshots; payment evidence is not replayed.
- The Edge Function catalogue returns variants and variant-level availability; checkout input now requires variant IDs.
- SQL fixtures for operations, legacy materialization, customer order history and creator workspace isolation were updated to use variant IDs.

### CI run

GitHub Actions run `49514039914` completed successfully at commit `9670616109368d188368e450d35b76003474a51d`:

- PostgreSQL 17.11 component suite: passed.
- PostgreSQL 17.11 single-release candidate include manifest: passed.
- PostgreSQL 16 component suite: passed.
- PostgreSQL 16 single-release candidate include manifest: passed.
- Deno type-check of the marketplace Edge Function: passed.

Run: https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49514039914

The candidate file is currently a psql include manifest that applies the individually reviewed SQL components. It is not yet the final consolidated, single-transaction production migration. CI uses disposable PostgreSQL/Supabase-compatible test fixtures; it does not constitute a live Paystack/Turnstile/Auth/PostgREST end-to-end test or a clone of all production grants and data.

## 8. Remaining release gates

1. Produce the final forward-only production delta migration against the live PostgreSQL 17.11 catalogue. Do not replay or recreate the seven deployed marketplace foundation tables or their existing policies.
2. Run that exact delta against a sanitized production-schema clone, including grants, RLS, constraints, indexes, triggers, function owners/ACLs and the live variant schema.
3. Complete concurrent stock-reservation, Paystack verification/retry, late-payment, fulfilment, customer-history/Auth/PostgREST and rollback/cutover tests.
4. Finish production image-storage migration and customer-history integration, with exact verified-email matching only.
5. Independently verify the authorised marketplace administrator before any admin provisioning.
6. Obtain explicit approval before any production migration, historical import, payment configuration change or old-shop cutover.

**Production remains unchanged.** No marketplace administrator has been provisioned, no legacy shop rows have been imported, and the Timau Union FC checkout and donations remain untouched. PR #1 remains a draft pending the production delta and remaining release gates.
