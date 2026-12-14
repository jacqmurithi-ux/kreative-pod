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
3. Confirm verified customer identity links using an auditable rule; unmatched or unverified customer identities remain guest/private historical records.
4. Complete customer-safe historical order tracking and the rollback/cutover rehearsal.
5. Assemble all required marketplace SQL components into one ordered, single-transaction production migration only after the remaining marketplace operations, projections, payouts, fulfilment/refund workflows and security review are complete.
6. Calculate SHA-256 from the exact final committed migration bytes, then publish the final release manifest, test run IDs, impact statement, import plan, rollback and post-deploy verification.

## Production boundary

No SQL has been applied to the production Supabase project. No legacy data has been imported. The existing `club-shop` Edge Function, Paystack/Turnstile settings, shop records, customer records, donations and `private.shop_checkout_rate_limits` remain untouched. The known RLS-disabled rate-limit table remains a separately scoped security issue; this work does not silently alter it.

**There is no final production migration checksum yet.** The two SQL files above are review components, not the final migration. The feature PR remains draft and unmerged.
