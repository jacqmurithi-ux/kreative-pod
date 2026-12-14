# KREATIVE POD — Legacy Timau Union FC Shop Import Status

**Status:** Import implementation in review; not a production release artifact.
**Target:** Supabase project `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11.
**Branch:** `feat/creator-workspace-supabase-foundation`.

## Implemented review components

- `supabase/review/20261215_kp_legacy_shop_archive_import.review.sql`
  - Batch-scoped, append-only private source archive for all six legacy shop tables.
  - Complete source rows stored as JSONB with source IDs, timestamps and SHA-256 payload fingerprints.
  - Dry-run reporting, payload conflict detection, orphan-reference detection, per-product stock reconciliation, separate order/line/payment totals and source-table SHARE locks.
  - Repeat snapshots are independently captured by batch; a failed write invocation raises and rolls back its archive inserts.

- `supabase/review/20261215_kp_legacy_shop_materializer.review.sql`
  - `private.kp_legacy_shop_reconciliation_manifest(batch_id, creator_id)` generates a complete per-record expected-source-to-target manifest for all eight marketplace target representations, checks mapping IDs and payload hashes, target existence/content and private typed details, and reports duplicate mapping totals.
  - Deterministic target UUIDs and typed mappings into `kp_products`, `kp_inventory`, `kp_orders`, `kp_creator_orders`, `kp_order_items`, `kp_payments`, `kp_inventory_events` and `kp_fulfilment_events`.
  - Private typed detail tables preserve legacy product image/options/customisation metadata, customer/contact and fulfilment details, order-line customisation, and payment provider evidence.
  - Private typed detail tables and the raw archive are append-only.
  - Existing target rows are compared to source values on retry; creator reassignment, conflicting mappings, orphaned parents/products, inconsistent stock arithmetic, non-integral KES values, order-line total mismatches and successful-payment mismatches block import.
  - Legacy payments are imported as historical payment records and payment-state events; no webhook replay, stock deduction, creator ledger posting or historical earnings are generated.
  - Imported active products are held in `pending_review`, not automatically published.

- Tests:
  - `supabase/tests/legacy-shop-archive.test.sql`
  - `supabase/tests/legacy-shop-materializer.test.sql` — includes wrong pre-existing mapping, target-content drift, duplicate target mapping, isolated stock arithmetic failure, retry idempotency, interrupted import rollback and full manifest assertions.
  - Existing `supabase/tests/operations-kernel.test.sql`

## Customer-safe historical order access — database contract implemented

- `supabase/review/20261215_kp_customer_order_history.review.sql` adds an authenticated customer-history RPC.
- Legacy orders are linked only when the signed-in Auth account has a confirmed email that exactly matches the archived customer email after case/whitespace normalization. Name and phone are never used as identity evidence; orders already linked to another Auth user are not reassigned.
- The returned projection includes order totals/payment state, creator suborders, product/quantity/price snapshots and fulfilment event timelines. It excludes archived phone numbers, delivery details, payment-provider references and raw provider payloads.
- Tests cover successful verified-email matching, no cross-customer order enumeration, rejection of unverified email accounts, and exclusion of private contact/delivery/payment evidence.
- [CI run 49404406098](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49404406098): Deno type-check plus the complete review-SQL sequence and all database tests passed on PostgreSQL 16 and PostgreSQL 17.11, including the new customer-history suite.
- This is database-contract validation in the disposable PostgreSQL harness. The customer account UI/Edge Function call path and actual Supabase Auth/PostgREST runtime integration are still not connected or validated.

## Read-only source reconciliation snapshot

The last inspected production snapshot showed:

| Source | Rows |
|---|---:|
| Products | 7 |
| Orders | 3 |
| Order lines | 3 |
| Payment records | 3 |
| Stock movements | 9 |
| Fulfilment events | 0 |

- Order amount total: **KES 860**
- Order-line total plus customisation fees: **KES 860**
- Payment-attempt amount total: **KES 860**
- All seven products reconciled individually: current stock equals summed stock movements.
- All nine stock movements passed `quantity_before + quantity_change = quantity_after`.
- Three payment references were distinct; no order had multiple successful payment records in the inspected snapshot.
- Donations were excluded from the shop import.

These are a read-only inspection snapshot, not a frozen cutover manifest. Source writes may change the data before any future approved import rehearsal.

## CI evidence

- [Run 49400917923](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49400917923): PostgreSQL 16 and 17.11 passed the archive and typed materializer suites, existing operations SQL and checkout/payment tests.
- [Run 49401417981](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49401417981): PostgreSQL 16 and 17.11 passed after adding movement arithmetic validation.
- [Run 49401749742](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49401749742): PostgreSQL 16 and 17.11 passed with the typed private detail-table append-only test included.
- [Run 49402998628](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49402998628): PostgreSQL 16 and 17.11 passed the adversarial mapping/drift/stock tests and initial generated per-record reconciliation manifest assertions.
- [Run 49403277373](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49403277373): PostgreSQL 16 and 17.11 passed after adding explicit source-payload-hash equality to the manifest status and assertions.

The harness is disposable PostgreSQL, not a full Supabase Auth, PostgREST, Storage API, Edge Function or Paystack emulator. A passing PostgreSQL 17.11 job does not replace target-project integration checks.

## Remaining import/release work

1. Verify all relevant production foreign keys, triggers, policies, grants, RLS behavior, SECURITY DEFINER owners and search paths against the live PostgreSQL 17.11 schema.
2. Decide and validate product image migration: source URLs and image arrays are preserved privately, but they are not yet copied into approved KREATIVE POD Storage objects or exposed as approved marketplace media.
3. Wire the customer-history RPC into the authenticated customer account/Edge Function flow and validate it against the actual Supabase Auth/PostgREST runtime; unmatched or unverified historical identities must remain guest/private records.
4. Complete the remaining marketplace customer projections, fulfilment/refund/dispute/return workflows, payout processing and operational controls, plus the rollback/cutover rehearsal.
5. Assemble all required marketplace SQL components into one ordered, single-transaction production migration only after the remaining marketplace operations and production security review are complete.
6. Run CI against that exact final migration file, calculate SHA-256 from the exact committed bytes, and publish the complete release manifest, test run IDs, impact statement, import plan, rollback and post-deployment verification.

## Production boundary

No SQL has been applied to the production Supabase project. No legacy data has been imported. The existing `club-shop` Edge Function, Paystack/Turnstile settings, shop records, customer records, donations and `private.shop_checkout_rate_limits` remain untouched. The known RLS-disabled rate-limit table remains a separately scoped security issue; this work does not silently alter it.

**There is no final production migration checksum yet.** The two SQL files above are review components, not the final migration. The feature PR remains draft and unmerged.
