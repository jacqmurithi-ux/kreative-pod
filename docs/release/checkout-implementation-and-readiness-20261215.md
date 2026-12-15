# KREATIVE POD checkout implementation and release-readiness report

**Assessment date:** 15 December 2026  
**Repository:** `jacqmurithi-ux/kreative-pod`  
**Release decision:** **NO-GO — checkout is not production-ready**

## Executive finding

The repository contains a Paystack-backed marketplace checkout path and SQL checkout/payment kernel tests. The tests currently documented as passing run against disposable PostgreSQL databases built from the candidate marketplace SQL. They do not prove that checkout works against the live Supabase schema or the live Supabase Auth/PostgREST/Edge Function/Paystack environment.

A read-only inspection of the linked production Supabase project found a material schema mismatch:

- Live inventory is `public.kp_variant_inventory`, keyed by `variant_id`.
- Live variant definitions are in `public.kp_product_variants`.
- Live products are in `public.kp_products`.
- The inspected live schema does not contain `kp_inventory`, `kp_orders`, `kp_order_items`, `kp_payments`, or `kp_inventory_reservations`.
- The current Edge Function checkout request and SQL checkout kernel use product-level `product_id` inventory and refer to `kp_inventory`; the SQL candidate also defines the product-level inventory model.

Consequently, the current checkout cannot be described as integrated with the live variant stock model. It must be reconciled to variant IDs and variant inventory before a real checkout test can pass.

## Evidence reviewed

1. Live Supabase `information_schema.columns` query, read-only:
   - `kp_products`: product identity, title, slug, base KES price and status.
   - `kp_product_variants`: variant identity, product/creator IDs, SKU, size, colour, attributes and optional price override.
   - `kp_variant_inventory`: variant ID, on-hand quantity, reserved quantity and update timestamp.
   - No live checkout/order/payment/reservation tables from the queried set were returned.
2. Live routine inspection found no deployed `kp_%checkout%` routine.
3. Repository Edge Function `supabase/functions/kp-marketplace/index.ts`:
   - Checkout accepts item `product_id` and quantity.
   - It calls `kp_create_checkout`, then checkout share-attribution RPC, then reads `kp_payments` and `kp_orders`, and initializes Paystack.
   - Webhook finalization reads `kp_payments` and calls `kp_record_verified_payment`.
4. SQL candidate `supabase/review/20261215_kp_marketplace_single_release.candidate.sql` and checkout tests:
   - Checkout kernel and tests use `kp_inventory` keyed by `product_id`.
5. Release manifest records CI run `49411509043` passing exact-candidate PostgreSQL 16 and 17.11 jobs, plus component kernel and Deno type-check jobs. Those are disposable CI environments, not the live Supabase schema.

## Test and verification matrix

| Area | Evidence/status | Release interpretation |
|---|---|---|
| PostgreSQL 16 candidate migration + SQL tests | Passing in CI run 49411509043, as recorded in repository manifest | Useful candidate-level evidence only |
| PostgreSQL 17.11 candidate migration + SQL tests | Passing in CI run 49411509043, as recorded in repository manifest | Useful candidate-level evidence only |
| Edge Function Deno type-check | Passing in the recorded component CI run | Type correctness does not prove runtime/database compatibility |
| Checkout schema vs live inventory | **Fail / incompatible** | Product-level inventory assumptions do not match variant-level live inventory |
| Live checkout RPC availability | **Not present in inspected live schema** | Checkout cannot create marketplace orders against current deployed objects |
| Live Supabase Auth/PostgREST integration | Not verified | Must test real session and authorization boundaries |
| Live Paystack initialization/webhook | Not verified | No real payment or webhook acceptance claim |
| Reservation expiry and concurrency on live schema | Not verified | Must test variant stock locking, reservation floor and expiry |
| Existing Timau Union FC shop and donations | Protected; no changes made during this assessment | Keep operating independently; no cutover |

## Required checkout implementation before retest

1. Define the authoritative cart line as a specific `variant_id` plus quantity. Validate that the variant belongs to an active, published product and active creator.
2. Resolve the effective price server-side from the variant override or product base price. Never trust a browser-supplied price, creator ID, stock quantity or total.
3. Implement transactional variant-level reservation against `kp_variant_inventory`, with row locking, available-stock checks, expiry and an idempotency key bound to a canonical request hash.
4. Persist parent order, creator suborders, immutable item/price snapshots, payment attempt and reservation records in one transaction. Multi-creator carts must not split payment attribution or duplicate deductions.
5. Make Paystack initialization retry-safe. Persist the provider reference before initialization; bind amount and currency to the stored order; handle initialization failure without leaking held stock.
6. Verify webhook HMAC against the exact raw request body, then independently verify the transaction with Paystack. Apply payment state, reservation consumption/release and ledger posting idempotently in one database transaction.
7. Define deterministic behaviour for late success after reservation expiry, duplicate events, conflicting event payload hashes, under/overpayment, refunded/disputed payments and provider verification outages.
8. Add automated tests for variant isolation, two buyers racing for the final unit, multi-creator carts, price tampering, inactive/unpublished variants, idempotent retries, failed initialization, duplicate/conflicting webhooks, late payment, expiry and exact-once stock/ledger effects.
9. Run those tests against the exact final migration on PostgreSQL 16 and 17.11, then validate the migration and Edge Function against a production-like Supabase environment with real Auth/PostgREST/Storage semantics and Paystack test mode.

## Production safeguards

- No production migration, checkout deployment, payment configuration change, Paystack secret/webhook change, live transaction, stock mutation, data import, PR merge or website cutover was performed for this assessment.
- Do not add marketplace-admin privileges as part of checkout work.
- Do not modify or retire the existing Timau Union FC `club-shop` function, shop records, customer logins, orders, donations, Paystack configuration or webhook.
- Keep marketplace checkout unavailable until the variant-aware implementation and its release gates are verified.

## Exit criteria for a GO decision

A release-readiness report can move to **GO** only when the variant-aware checkout implementation is committed, all automated tests pass on the exact final migration, Supabase runtime checks pass, Paystack test-mode initialization and webhook flows pass, concurrency/idempotency evidence is recorded, security review is closed, rollback is rehearsed, and the existing club shop regression suite passes.

**Current conclusion:** candidate SQL tests and static/type checks are positive progress, but they do not test the live variant inventory model. The checkout implementation must be aligned and retested before any marketplace payment activation or release.
