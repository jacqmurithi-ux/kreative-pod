# Creator workspace — Supabase integration contract

Status: implementation specification; not a production migration.
Project: Timau Union FC Supabase pilot owvvimydkjsjlrmnzvdi.
Frontend: GitHub Pages, static HTML/CSS/vanilla JS. Currency: integer KES. Timezone: Africa/Nairobi.

## Non-negotiable boundaries
- Marketplace data is isolated from the existing Timau Union FC club website and shop.
- Do not alter existing shop_* tables, club-shop Edge Function, Paystack webhook, Auth users, or club shop payment/order/stock history.
- No Vercel dependency, demo creators, sample sales, fake ledger entries, or seeded financial activity.
- Never expose Supabase service-role or Paystack secret keys in browser code.
- Production DDL and payment changes require reviewed migration SQL and explicit approval.
- All five creator workspace sections use the same authenticated Supabase user identity and one creator membership mapping.

## Existing-project reconnaissance
The configured Supabase project is active (Postgres 17). The public schema contains Timau Union FC website/shop tables; the private schema contains club role and admin helpers. The existing shop has its own product/order/payment/fulfilment tables and an active club-shop Edge Function. No kp_-prefixed marketplace tables were found in the inspected schema. The existing club shop manager permission helper must not be reused as creator authorization.

## Recommended isolated kp_ data model
All money columns are integer KES amounts, never floating point. Store timestamps as timestamptz and render in Africa/Nairobi.

| Table | Purpose | Creator visibility |
|---|---|---|
| kp_creators | Creator business/profile, status, owner Auth UUID | Own row; admin all |
| kp_creator_members | Auth user to creator membership; one account may control multiple creator workspaces only if explicitly granted | Own membership; admin all |
| kp_categories | Shared catalogue taxonomy | Read active; admin manage |
| kp_products / kp_product_images | Creator-owned listings, moderation state, price, SKU and media paths | Own products; public approved projection |
| kp_inventory / kp_inventory_events | Current stock and append-only stock movements/reservations | Own product inventory/history |
| kp_orders | One customer-facing parent order and payment reference | Customer own order; operations/admin |
| kp_creator_orders | Per-creator fulfilment sub-order | Assigned creator only |
| kp_order_items | Immutable purchased item, price and creator snapshots | Creator own lines; customer own parent order |
| kp_fulfilment_events | Append-only status transitions, actor, reason and evidence | Assigned creator sub-order; customer-safe projection |
| kp_payments / kp_webhook_events | Provider reference, verified status, amount/currency, idempotency and event processing | Server only; admin oversight |
| kp_commission_rules | Versioned commission and fee allocation rules | Admin only; creator sees applied snapshot |
| kp_creator_ledger | Append-only creator payable/receivable entries and immutable calculation snapshots | Creator own entries; admin all |
| kp_payout_batches / kp_payout_items / kp_payout_transfers | Cycle, cutoff, approvals, unique ledger allocations, transfer status and reconciliation | Creator own summaries; admin all |
| kp_notifications / kp_audit_events | Deduplicated notifications and privileged-action audit trail | Recipient only / operations only |

Use explicit foreign keys and composite constraints to prevent a creator order from containing another creator's order item. Snapshot product title, SKU, unit price, creator ID, commission rule/version and fee allocation at checkout; later catalogue changes must not rewrite historical sales.

## Authentication and authorization
- Reuse Supabase Auth; do not create a second password/account system.
- Resolve signed-in identity with auth.uid(). Never accept a creator ID from browser state as proof of access.
- kp_creator_members is authoritative mapping from Auth UUID to creator ID and membership status.
- Creator RLS predicates use trusted membership tied to auth.uid(), never raw_user_meta_data or client-editable user metadata.
- Creator access is read-first. Product/profile/inventory updates are limited to own records and allowed state transitions.
- Creators cannot write payment verification, commission rules, ledger entries, payout allocations, webhook events, audit rows, another creator's orders, or admin role assignments.
- Financial writes occur only through narrowly scoped server-side Edge Functions/database procedures after verified provider events and policy checks.
- Marketplace admin roles are assigned through a trusted admin-only process; never self-assign from browser form data.
- Exposed views must use security_invoker=true on Postgres 15+ and rely on underlying RLS. No owner-privileged view may bypass creator RLS.
- Keep sensitive schemas/tables unexposed. Grant only required schema/table/function privileges; RLS does not replace GRANTs.

## RLS access matrix
| Data | Anonymous | Customer | Creator | Operations/admin |
|---|---|---|---|---|
| Published products | Approved active only | Approved active only | Own all states | Full |
| Creator profile | Public fields only | Public fields only | Own profile | Full |
| Inventory | No direct access | No direct access | Own inventory via guarded action | Full |
| Parent orders | No direct access | Own order via secure identity/token | No parent-wide customer data | Full |
| Creator sub-orders/items | No | Own order-safe projection | Own creator rows only | Full |
| Fulfilment events | No | Customer-safe own-order events | Own sub-order only | Full |
| Payments/webhooks | No | Own payment-safe summary | No raw payment access | Full |
| Creator ledger | No | No | Own read-only ledger | Full, audited |
| Payouts | No | No | Own summary/status | Full, audited |
| Commission rules | No | No | Applied rate/snapshot only | Full |
| Audit/moderation | No | No | No | Restricted full |

Do not grant direct creator INSERT/UPDATE/DELETE on ledger, payments, webhook, payout batch/item, or fulfilment event history tables. Expose state-changing operations as guarded server-side actions; events are append-only.

## Workspace data contract
The same authenticated session loads all five modules. The frontend never calculates authoritative balances from raw order totals.
1. Overview: creator-safe aggregates for paid sales, net earnings, available balance, outstanding fulfilment count and next payout projection.
2. Sales & Earnings: verified paid order lines plus immutable ledger entries; gross, commission, fee allocation, refunds/adjustments, pending earnings and net.
3. Payouts: own payout batches, included/held ledger entries, projected next 15th and month-end amount, paid status and reference. Available balance includes only delivered/collected, reconciled eligible earnings.
4. Orders & Fulfilment: own creator sub-orders and lines only; status changes through guarded endpoint and append-only events.
5. Products & Inventory: own products, image paths, approval state, current stock and movement history.
Use one shared client session and one data-access layer with explicit functions per module. Missing/expired session returns to sign-in; authenticated users without active creator membership see access-pending, never another creator's records.

## Financial integrity and Paystack boundary
- Marketplace checkout uses a dedicated endpoint and distinct reference namespace. It must not call or mutate club-shop.
- Verify webhook signature and server-side payment status/amount/currency/reference before marking payment successful.
- Enforce unique provider event ID and unique payment reference; process each event transactionally and idempotently.
- On verified payment, atomically finalize parent order, allocate creator sub-orders, commit inventory movements and append creator ledger entries from frozen line/commission snapshots.
- Failed, pending, duplicate, refunded, disputed or mismatched events do not create duplicate earnings.
- Do not assume Paystack split settlement, escrow or automatic creator transfers. Confirm account eligibility, product support and compliance requirements first. Until then, merchant settlement and creator payouts remain separately reconciled.
- Earnings become payout-eligible only after delivery or collection is confirmed and applicable refund, dispute and reconciliation checks pass. A verified payment before fulfilment is recorded as pending creator earnings, not available balance. A dispatch update alone never makes earnings eligible.
- Payout batch creation locks eligible ledger rows and uniquely allocates each entry once. Batch is immutable after approval; later corrections use new adjustment entries.
- Schedule: 15th and actual month-end (last calendar day where no 30th). Cutoff time, fulfilment eligibility, minimum payout, payout method and weekend/holiday handling remain configurable policy decisions.

## Fulfilment integrity
One customer checkout creates one parent order and one creator sub-order per participating creator. A creator advances only their own sub-order. Parent progress is derived from all child sub-orders; partial fulfilment remains visible. Dispatch is not delivery proof. Record confirmation source (customer, courier evidence or authorized operations), timestamp, actor and evidence reference. Cross-creator exceptions, cancellation/refund approval and overrides are operations-only and audited.

## Implementation sequence and release gates
1. Payout eligibility confirmed: only after delivery/collection confirmation and refund/dispute/reconciliation checks. Finalize creator/admin role assignment model and remaining payout mechanics (cutoff, minimum, payout method, weekend/holiday handling).
2. Build namespaced schema and RLS migration in a development branch; do not apply to production yet.
3. Add automated RLS tests using at least two creator identities, a customer, anonymous access and operations/admin. Include cross-creator IDOR attempts and attempted ledger/payment writes.
4. Implement dedicated server-side payment/order/fulfilment/ledger functions with idempotency and audit logging.
5. Add Supabase browser client using only publishable/anon key and connect one session to all five panels.
6. Verify every module using real test identities and payment-provider test mode. No fabricated production financial records.
7. Run Supabase security/performance advisors and review exposed tables, functions, views and Storage policies.
8. Obtain explicit approval before production migration or live Paystack endpoint changes.

## Current status
- Supabase project is active and has existing club-shop infrastructure.
- No marketplace-specific kp_ tables were present in the inspected schema.
- creator/dashboard.html is a static layout prototype with no login, Supabase client or live data access.
- No schema, RLS, payment, inventory or payout changes have been applied as part of this specification.

## Customer reviews and marketplace discovery
- Customers may review only a product line they purchased after verified delivery or collection; one review per order line, with repeat reviews allowed only for a separately purchased line.
- Ratings are tied to verified order items and cannot be submitted by the creator for their own product. Review count, average rating and moderation state are derived from visible verified-purchase reviews.
- Recommendations combine relevance, confidence-adjusted rating, verified sales velocity, freshness and stock availability. Do not rank solely by raw average stars; a small number of reviews must not overpower a well-reviewed product.
- Supported sorts: Recommended, Top rated, Best sellers, Most reviewed, New arrivals, Price low-to-high and Price high-to-low.
- Common filters: category/subcategory, KES price range, minimum rating, creator, stock availability, made-to-order, condition, delivery/collection availability when coverage is modelled, and date added.
- Search covers product title/description, category and creator name. Filters are combinable, shareable in the URL, show active chips and provide clear-all/empty states.
- Public discovery must exclude unpublished products, suspended creators and private order/review data. Sponsored/featured placement must be clearly labelled and must not masquerade as organic ranking.
- Automated tests must cover verified-purchase review eligibility, duplicate review prevention, Creator A/B isolation, cross-creator IDOR, forbidden financial writes, anonymous access and customer-safe order visibility.
