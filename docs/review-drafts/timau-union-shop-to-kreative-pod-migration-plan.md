# Timau Union FC Shop → Timau Sports on KREATIVE POD Migration Plan

**Status:** Architecture decision recorded; planning only. No production changes approved or applied.
**Target project:** Supabase `owvvimydkjsjlrmnzvdi` (Timau Union FC production project)
**Repository:** `jacqmurithi-ux/kreative-pod`
**Branch:** `feat/creator-workspace-supabase-foundation`

## 1. Product decision

KREATIVE POD is the single marketplace storefront. **Timau Sports** is the public creator storefront brand and first migrated seller, operated by the founding club, **Timau Union FC**. The creator record must retain the verified club ownership/administrative relationship while presenting `Timau Sports` as its public display name and `timau-sports` as its stable slug. There must not be two independent merchandise storefronts on the Timau Union FC website.

The customer experience becomes:
- One public KREATIVE POD catalogue containing products from all approved creators, including Timau Union FC.
- One shared cart, checkout, Paystack payment initiation, customer order history and order-tracking experience.
- A creator identity/profile branded **Timau Sports**, with ownership and creator-level management permissions held by the verified Timau Union FC operator.
- Club website navigation and merchandise calls-to-action point to the KREATIVE POD marketplace (and optionally a filtered Timau Union FC creator view); they do not open a separate club checkout.
- Club donations/fundraising remain a separate, clearly labelled contribution flow. Donations are not merchandise orders, product sales, creator revenue or creator earnings.

## 2. Existing production facts inspected read-only

Project `owvvimydkjsjlrmnzvdi` is active and healthy on PostgreSQL 17.11. The inspected production catalogue contains no `kp_*` tables yet.

Existing club shop objects include:
- `public.shop_products` — 7 product records at inspection.
- `public.shop_orders` — 3 order records.
- `public.shop_order_items` — order lines.
- `public.shop_payments` — Paystack payment references and verification state.
- `public.shop_stock_movements` — stock movement history.
- `public.shop_fulfillment_events` — fulfilment history.
- `public.shop_hero_collages` — existing shop presentation content.
- `public.shop_kenya_public_holidays` — existing delivery date support.
- `public.club_donations` — separate club donation records.
- `private.shop_checkout_rate_limits` — existing checkout rate-limit data.

The current active `club-shop` Edge Function is version 18. It handles club shop actions including checkout, payment verification/webhooks, account orders, bestseller aggregation, impact summary and donation payment finalization. It uses existing Paystack and Turnstile secrets. Do not replace or modify this function as part of the initial marketplace build.

The existing shop schema has useful history and constraints, but its order model is not the marketplace parent-order / creator-suborder model. It must not be relabelled in place or assumed to be directly interchangeable with `kp_*` tables.

## 3. Data migration principles

1. Preserve every source row and original primary key in the existing `shop_*` tables during migration and rollback window.
2. Do not delete, truncate, rename, repurpose or rewrite historical shop records as a migration shortcut.
3. Import through explicit, idempotent mapping tables and deterministic source-to-target keys.
4. Preserve source product IDs, order IDs, item IDs, payment references, timestamps, statuses, quantities, KES amounts, customer contact details, stock movement entries and fulfilment events.
5. Preserve original payment payloads and Paystack references as historical evidence; do not replay old webhooks or charge customers again.
6. Historical records are imported as historical marketplace records, not newly created sales. Do not create duplicate revenue or ledger earnings from the import.
7. Reconcile row counts and totals by product, order, payment status, currency, stock movement and fulfilment status before cutover.
8. Existing club donation records and the donation flow stay outside product/order/creator-ledger migration.
9. Keep existing customer identity links only where already verified. Do not guess or merge customer accounts based on names or phone numbers.
10. Preserve product images and artwork by retaining/validating their existing Storage object paths and URLs; do not assume URL paths are portable without checking bucket/policies.

## 4. Target creator and catalog model

Create one trusted marketplace creator record for the club-operated **Timau Sports** storefront with:
- Stable creator slug: `timau-sports`.
- Public display name: `Timau Sports`; identify Timau Union FC as the founding/operating club in the profile story and ownership metadata.
- Creator status initially set to a controlled onboarding/review state, then activated after verification.
- Creator owner/admin membership assigned through a trusted server-side admin process; never self-claimable by arbitrary Auth users.
- Existing club shop products mapped to this creator.
- Creator-level access only to its own catalogue, inventory, order lines/suborders, fulfilment actions and creator ledger summaries.

The creator profile is not a second storefront. A filtered creator page is a view within the same marketplace catalogue and uses the same cart and checkout.

## 5. Historical data mapping

| Existing source | Marketplace target | Migration rule |
|---|---|---|
| `shop_products` | `kp_products` | One target product per source product; map creator_id to the verified Timau Sports creator record; preserve product ID in a source mapping table; map active state to publication state after review. |
| `shop_products.stock_quantity` | `kp_inventory` | Import a verified opening balance with source reference; reconcile against the latest source stock movement. |
| `shop_stock_movements` | `kp_inventory_events` | Import as historical events with source IDs/timestamps and a migration origin marker; no new live stock deduction. |
| `shop_orders` | `kp_orders` | One historical parent order per source order; preserve order number, customer details, fulfillment selection, amounts, status and timestamps. |
| `shop_order_items` | `kp_order_items` + `kp_creator_orders` | All existing club shop lines belong to the Timau Sports creator suborder; preserve product snapshots, price, quantity, customization and totals. |
| `shop_payments` | `kp_payments` | Preserve reference, provider, amount, status, verified time and provider evidence; mark as legacy-imported and read-only. |
| `shop_fulfillment_events` | `kp_fulfilment_events` | Preserve each event as historical, including actor, status transition, note and timestamp. |
| Existing account order ownership | Customer order projection | Preserve only verified Auth ownership; otherwise keep guest/contact-based legacy ownership without inventing an Auth link. |
| `club_donations` | No marketplace order target | Remain club donations; expose separately from shop sales and creator earnings. |

Exact column transforms, status mapping, constraints and historical payout/ledger treatment must be finalized after reviewing the full source DDL, policies, RPC definitions and representative records. No automatic creator earnings should be generated for legacy orders.

## 6. New checkout and payments after cutover

- New marketplace orders are created only through the KREATIVE POD server-side checkout path.
- One customer parent order can create multiple creator suborders.
- One customer payment covers the parent order. Payment verification is performed server-side against the exact Paystack reference, amount and KES currency.
- Marketplace references use a distinct namespace/metadata discriminator and are routed only to the new marketplace webhook/finalization path.
- The old `club-shop` webhook continues to recognize and process its legacy references while legacy reconciliation is required. The new endpoint must not route marketplace events into the old shop finalizer.
- Duplicate webhook deliveries must not duplicate payment finalization, stock deductions, sales, creator ledger postings or notifications.
- Do not assume Paystack split settlement or escrow. Creator payouts remain controlled, reconciled payouts under marketplace policy.
- Donation payment references and donation webhook handling remain separate from merchandise payments.

## 7. Website and cutover experience

Before cutover:
- Build and validate the complete marketplace storefront and creator dashboard.
- Import and reconcile the Timau Sports catalogue and historical records in a non-destructive manner.
- Verify existing product image paths, stock, checkout, account orders, customer tracking, webhook idempotency and creator isolation.
- Ensure all new marketplace purchases are recorded only in `kp_*` tables.

At cutover:
- Route Timau Union FC website merchandise links to the KREATIVE POD marketplace.
- Replace the old separate shop experience with a redirect or a clear transition page to the marketplace; do not leave two active merchandise checkouts.
- Preserve a legacy order lookup path for existing customers until migrated historical order tracking is verified.
- Do not remove the old shop database tables, Edge Function, secrets, Storage objects or migration history during cutover.
- Keep club donations available as a separate support action.

Rollback:
- Revert website routing to the last known working public page if marketplace checkout is unhealthy.
- Do not reverse, delete or overwrite completed payment/stock/history records. Reconcile in-flight orders individually.
- Keep legacy data and the old Edge Function available until rollback and reconciliation windows close.

## 8. Required implementation and release gates

### Gate A — source-system inventory
- Inspect full table DDL, indexes, foreign keys, triggers, policies, grants, RPCs, Storage buckets/policies and Edge Function dependencies.
- Identify all active product/order/payment/stock/fulfilment workflows and the public URLs that currently link to the shop.
- Review legacy records with privacy controls; no customer secrets or payment credentials in reports.

### Gate B — marketplace foundation
- Finish and review the `kp_*` schema, creator memberships, marketplace admin provisioning, public-safe product projection and customer-safe order projection.
- Add immutable source mapping tables and migration audit metadata.
- Complete guarded checkout, Paystack webhook verification, idempotent finalization, stock reservation and ledger operations.
- Keep all grants and policies scoped to marketplace objects.

### Gate C — import rehearsal and reconciliation
- Use deterministic, rerunnable import routines with dry-run/report mode.
- Compare source and target row counts, amounts and statuses; check orphaned foreign keys and duplicate mappings.
- Reconcile stock as of a defined cutover timestamp, including movements during the migration window.
- Verify historical payment and fulfillment records are not reprocessed as new events or earnings.
- Validate customer privacy and creator isolation.

### Gate D — controlled cutover
- Obtain explicit approval for the exact production migration, data import, Edge Function deployment, website routing and cutover window as separate actions.
- Freeze or queue legacy shop writes for the brief final reconciliation window, without affecting club donations.
- Run the approved import, verify reconciliation, then switch public merchandise links and checkout.
- Monitor payment webhooks, orders, stock and customer support after cutover.

## 9. Out of scope / prohibited without separate approval

- Applying any SQL migration to production.
- Modifying or replacing the current `club-shop` Edge Function.
- Changing Paystack or Turnstile secrets, webhook configuration or payment callbacks.
- Deleting/renaming old shop tables, historical rows, Storage files or migration history.
- Migrating club donations into creator sales or revenue.
- Generating creator earnings or payouts from historical shop payments without a separately approved accounting policy.
- Changing existing Auth users, club roles, or club administrator permissions to grant marketplace access automatically.
- Making the Timau Union FC creator public/active before ownership and catalogue review.

## 10. Current status

The approved storefront brand decision is **Timau Sports**; Timau Union FC remains the founding/operating club. This document records the architecture direction and a safe migration sequence. It is not executable SQL and does not authorize production writes. Production inspection to date is read-only. The current consolidated foundation SQL remains a review draft and must be updated to support creator-owned catalogue and the migration mapping model before any final migration is proposed.


## 11. Stage 1 implementation companion

The detailed Stage 1 target design, trusted creator provisioning contract, source-to-target mapping model, idempotent import/reconciliation algorithm, transactional marketplace operation contracts, security requirements and release gates are maintained in:

- `docs/review-drafts/stage-1-marketplace-foundation-and-migration-spec.md`
- `docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql` (base review candidate)
- `docs/review-drafts/kp-marketplace-stage1-onboarding-migration-addendum.review.sql` (ordered Stage 1 addendum; review only)

The base SQL plus its Stage 1 addendum now contain review-draft structures for:
- superadmin-attested creator ownership verification and pending creator-owner provisioning;
- separate creator activation after catalogue review;
- append-only provisioning events;
- migration batch metadata, immutable source-to-target mappings and sanitized row outcomes;
- checkout idempotency, inventory reservations and a transactional outbox.

Important: these additions are still unparsed and untested review material. The transactional checkout, payment finalization, inventory workers, fulfilment transitions, ledger posting, payout procedures, safe public/customer projections, storage policies, marketplace admin bootstrap and historical importer are not yet complete. No production SQL or data import has been applied. The detailed companion specification does not authorize production writes or cutover.

