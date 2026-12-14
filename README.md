# KREATIVE POD

**Union for Creators.**  
Create. Connect. Sell. Grow.

KREATIVE POD is a creator-commerce and lifestyle marketplace being piloted through Timau Union FC in Timau, Kenya.

## Pilot principles

- KREATIVE POD is the long-term independent platform brand.
- Timau Union FC is the founding launch partner for the pilot.
- The pilot is built as a static website on GitHub Pages with Supabase as the persistent backend.
- The platform must be portable to `kreativepod.co.ke` when the business is ready to operate independently.
- The existing Timau Union FC website, shop, authentication and production data must remain undisturbed.

## Technology

- Frontend: HTML, CSS and vanilla JavaScript (no Vercel dependency).
- Hosting: GitHub Pages.
- Backend: Supabase (Postgres, Auth, Storage and Edge Functions where required).
- Currency: KES.
- Business timezone: Africa/Nairobi.

## Development safeguards

1. Never commit Supabase service-role keys, payment secrets or other credentials.
2. Use a separate, clearly namespaced set of marketplace tables and policies in Supabase.
3. Review schema, RLS policies and migration SQL before applying production changes.
4. Do not modify Timau Union FC shop tables, payment flows or existing authentication without an explicit migration plan and approval.
5. Keep payment, order, commission and inventory records auditable.

## Initial build sequence

1. Establish the KREATIVE POD visual identity and responsive Union for Creators homepage.
2. Implement the central marketplace catalogue, creator-attributed product sharing and discovery filters.
3. Define the pilot marketplace roles and customer/creator journeys.
4. Design and review the isolated Supabase schema, RLS policies and privacy-safe public catalogue.
5. Implement shared cart, checkout, order management, creator fulfilment and payouts.
6. Preserve and reconcile all Timau Union FC shop history before approved cutover.
7. Test the pilot before switching the Timau Union FC merchandise links.

## Local preview

Open `index.html` in a browser. No build step is required.

## Marketplace storefront and checkout model

**KREATIVE POD has one shared public storefront for every creator.** Do not build a separate public e-commerce store or separate checkout for each creator.

### Customer experience
- All approved creator products appear in one central catalogue and shared storefront.
- Customers browse and search across all creators, categories and products in one place.
- Each product identifies its creator (for attribution and trust), but creator identity does not create a separate shop or checkout.
- A customer can add products from multiple creators to one shared cart.
- The intended customer journey is one cart and one unified checkout.

### Behind-the-scenes operations
- Every product is linked to its creator account.
- A completed marketplace order is recorded as one customer-facing parent order.
- The system groups relevant order items into creator-specific fulfilment sub-orders.
- Creators should only access their own products, relevant customer order details and their own fulfilment tasks.
- Marketplace administrators have oversight across the full catalogue, orders, creators, commissions and settlements.
- Commission and creator payable amounts must be recorded transparently and auditable.

### Checkout and payment implementation
- Design the data model to support multi-creator carts and one customer checkout.
- Do not assume that a payment gateway automatically supports split settlement to multiple Kenyan creators. Verify the selected provider's marketplace, split-payment and payout capabilities before implementing live money movement.
- If automated split settlement is not supported or approved, the platform can record creator balances and use an approved, reconciled payout process. Do not represent internal ledger balances as funds held in escrow.
- Shipping and fulfilment may differ by creator even though the buyer uses one checkout. Show delivery costs and expectations clearly before payment.
- A partial seller fulfilment issue must not silently mark the entire parent order complete.

### Product design rule
Creator profiles may exist as identity/about pages, but **they are not separate storefronts**. Product discovery, cart and checkout remain centralized under KREATIVE POD.

## Payments and creator earnings

KREATIVE POD uses the existing Timau Union FC Paystack integration as the initial payment gateway for the pilot, subject to a technical and account-configuration review. Reuse only the payment methods already enabled and approved on that Paystack account. Never expose or commit Paystack secret keys.

The customer experience is one shared marketplace checkout. A customer may buy products from multiple creators in one cart and make one payment. Each order item retains its creator attribution, and the platform records one parent customer order with creator-specific fulfilment sub-orders.

Creator financial dashboard requirements:
- Show each creator their own paid sales, units sold, order history and item-level sales.
- Show gross sales, platform commission, any allocated gateway fees, refunds/adjustments, net earnings, pending balance, available balance and amounts already paid out as distinct figures.
- Provide transaction-level detail so each balance can be traced to successful payments, order items, commission entries, refunds and payout records.
- Do not count an order as paid from a browser redirect or client-side status. Confirm payment through a verified Paystack webhook/server-side verification.
- Process webhook events idempotently; duplicate notifications must not duplicate sales, stock deductions, commissions or ledger entries.
- Preserve immutable financial snapshots and an auditable append-only creator ledger. Corrections use adjustment entries, not destructive edits to financial history.
- Restrict each creator to their own products, fulfilment orders and financial records. Platform administrators may have marketplace-wide access according to role and audit policy.

Creator balances are marketplace accounting records, not proof that funds are held in escrow or automatically split by Paystack. Until Paystack split-settlement capability, account eligibility and applicable compliance requirements are confirmed, funds settle through the existing approved merchant account and creator payouts are recorded and reconciled separately using an approved payout process. Do not promise automatic split payouts.

The existing club-shop Edge Function, webhooks, payment references, orders, stock and customer-facing payment flow must not be modified or disrupted by the marketplace pilot. Prefer a dedicated marketplace payment endpoint and distinct references/metadata, while reusing the existing gateway credentials only through secure server-side configuration after review.

## Creator payout schedule and earnings projections

Creator payouts are scheduled twice each month:
- **15th payout:** the first monthly payout run.
- **30th payout:** the second monthly payout run (use the actual last calendar day in months with fewer than 30 days).

The creator dashboard must show a forward-looking payout projection for the next 15th and month-end payout, with an itemised explanation of which orders and ledger entries contribute to the estimate. Clearly distinguish estimated/projection amounts from confirmed payable balances; projections are not guarantees or proof of funds received.

Payout calculation must be based on the creator's reconciled ledger, not simply total sales or the current cart/order total. Include only successful, verified payments and apply the configured fulfilment/eligibility, refund, dispute and reconciliation rules. Hold disputed, refunded, reversed or otherwise ineligible amounts from payout and show the reason. Do not silently remove or overwrite ledger entries.

For each payout cycle, record a cutoff timestamp in Africa/Nairobi, the eligible ledger entries included, excluded/held entries and reasons, the calculated amount, approval, payout reference, transfer status and reconciliation result. Freeze an auditable payout batch before execution; corrections after the batch are recorded as subsequent adjustments. Prevent the same ledger entries from being paid in more than one batch.

The exact cutoff time, treatment of orders not yet fulfilled, minimum payout threshold, creator payout method and handling when the 15th/month-end falls on a weekend or public holiday must be configurable and communicated before launch. Do not invent or silently assume these commercial terms. Any delayed or failed payout must remain visible with its status and reason.

## Customer order journey and creator fulfilment tracking

Every creator has a private fulfilment workspace for only their own creator sub-orders and order items. Customers receive one unified parent-order tracking view, even when the cart contains products from several creators and shipments progress independently.

Customer-facing journey states:
1. Order placed.
2. Payment confirmed (only after verified Paystack webhook/server-side verification).
3. Processing / creator preparing items.
4. Ready for dispatch or collection.
5. Dispatched / in transit.
6. Delivered or collected.
7. Completed.

Creator fulfilment controls must support:
- Accept/acknowledge an assigned order and show preparation status.
- Update item availability and preparation progress.
- Mark items ready for dispatch/collection.
- Record dispatch date/time, fulfilment method, courier or collection details and tracking reference where applicable.
- Add customer-safe fulfilment notes and delivery evidence where appropriate.
- Record delivery/collection confirmation, with the confirmation source and timestamp.
- Report delays, failed delivery, customer contact required, cancellation requests, returns and other exceptions for operations review.

A creator may update only their own sub-order and items. A creator's status update must not falsely mark the entire parent order delivered or completed when other creators' items remain outstanding. Parent-order progress is derived from all creator sub-orders and their item-level states. Partial fulfilment must be visible to the customer, including which items are ready, dispatched, delivered or delayed.

Keep an append-only status-event history with actor, timestamp in Africa/Nairobi, previous state, new state, reason and relevant evidence/reference. Do not allow silent history edits. Notify customers when payment is confirmed and when meaningful fulfilment milestones or exceptions occur; avoid duplicate notifications when webhook or status events are retried.

Only authorized operations/admin roles may resolve cross-creator exceptions, approve cancellations/refunds or override fulfilment states, with an audit trail. Delivery confirmation should record its source (customer confirmation, verified courier evidence or authorized operations confirmation); do not treat a creator clicking "dispatched" as proof of delivery. Creator dashboards should show order age, promised/estimated fulfilment dates, overdue orders and outstanding actions.

## Creator workspace — feature-branch implementation

The responsive workspace at `creator/dashboard.html` contains:
- Overview
- Sales & Earnings
- Payouts (15th and month-end)
- Orders & Fulfilment
- Products & Inventory
- Performance

The feature branch now authenticates with the existing Supabase Auth session, loads creator products through creator membership RLS, and reads sales, earnings, payout allocations, creator sub-orders and discovery metrics through `public.kp_get_creator_workspace()`. That RPC derives creator scope only from `auth.uid()` and active `kp_creator_members`; the browser does not supply a creator ID. The Edge Function also exposes an authenticated production-completion action that calls the guarded service-role RPC, which rechecks membership, verified payment and active holds.

**Release boundary:** these marketplace tables and RPCs are still review migration components and are not deployed to production. The dashboard must show setup pending until the approved migration is applied. The current operations action marks production ready only; dispatch, delivery/collection evidence, exceptions, refunds, disputes, customer notifications and actual payout execution remain separate release work. Payout figures are ledger projections/records, not automated or escrowed transfers.
