# KREATIVE POD — Stage 1 Foundation & Timau Union FC Migration Specification

**Status:** Review draft only — not approved for execution  
**Repository:** `jacqmurithi-ux/kreative-pod`  
**Branch:** `feat/creator-workspace-supabase-foundation`  
**Supabase target:** `owvvimydkjsjlrmnzvdi` (main Timau Union FC production project)  
**Frontend:** GitHub Pages / static HTML, CSS and JavaScript  
**Currency / timezone:** Integer KES / Africa/Nairobi

This document accompanies two ordered SQL review artifacts: `kp-marketplace-foundation-consolidated.review.sql` (base) and `kp-marketplace-stage1-onboarding-migration-addendum.review.sql` (Stage 1 additions). They are review drafts, not executable release migrations. They do not authorize production writes or a cutover.

## 1. Product and system boundary

KREATIVE POD is the only merchandise marketplace. Timau Union FC is its founding creator and first migrated seller, not a separate shop.

- One public catalogue, shared cart, checkout, Paystack payment and customer order-tracking experience.
- One parent customer order may contain multiple creator suborders.
- Each creator sees only its own products, inventory, suborders, order lines, fulfilment and creator ledger.
- Timau Union FC website merchandise links will eventually route to KREATIVE POD or its filtered creator view.
- Club donations remain a separate contribution product and are never imported as merchandise orders, sales, creator revenue or ledger earnings.
- Existing `shop_*` tables, `club-shop` Edge Function, Paystack/Turnstile configuration, customer records, storage objects, Auth users and historical records remain untouched until a separately approved cutover.

## 2. SQL review artifacts and current coverage

The base foundation and Stage 1 addendum are reviewed together in this order. The base contains the initial marketplace tables and RLS baseline; the addendum contains:
- Existing creator, product, inventory, parent-order, creator-suborder, item, payment, webhook, commission, ledger, payout, review and delivery-confirmation foundations.
- Trusted superadmin-only creator owner provisioning and a separate activation step.
- Creator verification and append-only provisioning history.
- Migration batch metadata, source-record mappings and sanitized row-level outcomes.
- Checkout idempotency, inventory reservation and transactional outbox primitives.
- RLS enablement for these additional tables, with no direct browser grants for migration, payment, reservation, outbox or verification records.
- Append-only guards for source mappings, migration row results, creator verification, provisioning events and existing financial/event records.

The two SQL files remain **review candidates**, not a complete migration. No SQL parser, local PostgreSQL, pgTAP or isolated integration execution has been performed. The server-side procedures and Edge Functions described below remain implementation requirements, not completed code. Do not apply either file to production.

## 3. Timau Union FC creator onboarding and ownership

### 3.1 Trusted provisioning

1. Confirm the club's legal/operational identity and the person authorized to control its marketplace creator account.
2. Identify the exact existing Supabase Auth user UUID for that person. Do not create a second account or infer identity from a name, phone number or email match.
3. A marketplace superadmin attests the verification method, private evidence reference and reason through the guarded provisioning function.
4. The function creates the creator with slug `timau-union-fc`, creates a verified ownership record, assigns the selected Auth user as `owner`, and records an append-only provisioning event.
5. The creator remains `pending`. A separate superadmin activation action is allowed only after ownership and initial catalogue review.
6. Suspending or replacing an owner must be a separate audited workflow. Never rewrite old event history.

The SQL function checks that the target Auth UUID exists; the operator must separately verify that the account is the intended, controlled account. Do not place identity documents, personal contact data or secrets in evidence-reference fields. Store only a protected evidence pointer and a concise reason.

### 3.2 Role boundaries

- Marketplace roles live only in `kp_marketplace_admins` and creator memberships.
- Existing Timau Union FC club roles and `private.platform_admins` do not automatically confer marketplace privileges.
- Creator owner/manager/fulfilment roles do not grant marketplace-wide administration.
- Creator ownership cannot be self-claimed or changed through browser DML.
- Marketplace admin bootstrap itself is still a controlled pre-deployment task: no admin should be inserted until the exact operator identity and bootstrap procedure are reviewed and approved.

## 4. Legacy source mapping and import manifest

The immutable `kp_source_record_map` is keyed by source system, source entity, source record ID and target entity. This permits one legacy row to map to more than one target entity where required (for example, a source order maps to both a marketplace parent order and its Timau creator suborder). Target identity is unique per target entity.

| Legacy source | Marketplace target | Required treatment |
|---|---|---|
| `shop_products` | `kp_products` | One product per source product; creator is Timau Union FC; preserve source ID, SKU/title/description/price and review publication status. |
| `shop_products` | `kp_inventory` | Map the same source product to its target inventory row; opening balance reconciled against stock movements. |
| `shop_orders` | `kp_orders` | Preserve order number, customer snapshot, amounts, delivery choice, status and timestamps. |
| `shop_orders` | `kp_creator_orders` | One Timau creator suborder for each imported historical parent order. |
| `shop_order_items` | `kp_order_items` | Preserve item-to-order relationship, product snapshot, quantity, unit price, customization and totals. |
| `shop_payments` | `kp_payments` | Preserve provider/reference/amount/currency/status/verification evidence as legacy historical payment; never replay. |
| `shop_stock_movements` | `kp_inventory_events` | Import immutable historical movements; do not apply them as fresh live stock deductions. |
| `shop_fulfillment_events` | `kp_fulfilment_events` | Preserve status transition, actor where known, reason/evidence and original timestamp. |
| `shop_hero_collages` | No automatic import | Review presentation content separately; preserve original rows and storage objects. |
| `shop_kenya_public_holidays` | No automatic import | Review whether marketplace fulfilment policy needs a separate shared calendar. |
| `club_donations` | No target | Remain entirely outside marketplace orders, sales and creator earnings. |
| `private.shop_checkout_rate_limits` | No target | Existing club-shop infrastructure; separate security review only. |

### 4.1 Source data safety

- Preserve source primary keys as text in mapping records; legacy key types may differ.
- Compute a deterministic SHA-256 hash from a canonical, explicitly selected source-row representation. Do not hash unstable JSON serialization.
- Do not copy full Paystack webhook payloads, customer secrets, passwords, tokens or unnecessary PII into migration audit tables.
- Preserve customer Auth linkage only where the existing ownership link is already verified.
- Do not merge customer accounts using names, emails or phone numbers as a guess.
- Retain existing Storage bucket/object paths until access policy, URL longevity and image loading are verified.
- No automatic creator earnings or payout balances are created from imported historical payments.
- Existing source tables and rows remain available throughout the rollback and legacy-order lookup window.

## 5. Idempotent migration and reconciliation protocol

### 5.1 Batch lifecycle

Each rehearsal/import uses a `kp_migration_batches` record with:
- source system and fixed source snapshot timestamp;
- `dry_run=true` by default;
- state: planned → running → validated → committed, or failed/rolled_back;
- source manifest and sanitized reconciliation summary;
- creator/operator and timestamps.

Every source row receives a deterministic outcome in `kp_migration_row_results`: preview_insert, inserted, already_mapped, conflict, skipped or error. Diagnostics must be sanitized and must not contain customer contact details or provider secrets.

### 5.2 Import algorithm

1. Read source data using a stable snapshot boundary; record the extraction time and source manifest.
2. Normalize source rows with explicit field mappings and explicit status/amount/currency conversion rules.
3. Calculate canonical row hashes.
4. Check the source-to-target map:
   - no mapping: eligible for preview/insert;
   - mapping exists and hash matches: `already_mapped`, no write;
   - mapping exists but hash differs: `conflict`, stop that record for manual review; never overwrite target history.
5. Validate parent/child relationships and all required target references before insert.
6. In dry-run mode, write only the approved batch/report metadata and row outcomes; do not create marketplace business records or change inventory.
7. In approved import mode, insert target records and mapping rows in one transaction per bounded batch. A failed transaction must leave neither partial target rows nor orphan mappings.
8. Import inventory opening balances separately from historical movement events. The final opening balance must reconcile to the source quantity as of the chosen cutover timestamp.
9. Import payments and fulfilment as historical records only. Do not call payment finalization, decrement stock, send customer notifications or post ledger entries.
10. Re-run the same batch safely. Matching mappings must skip; changed source rows must conflict and require a reviewed correction plan.

### 5.3 Required reconciliation report

Before cutover, produce source-versus-target counts and KES totals for:
- products by publication/active state;
- parent orders by status and currency;
- order items by quantity and line total;
- payments by provider, status, currency and amount;
- stock opening balance plus movements by product;
- fulfilment events by event/status;
- missing or ambiguous customer ownership;
- unmapped source records, duplicate mappings, target orphans and hash conflicts.

All differences require a documented explanation and explicit sign-off. Donation totals must be absent from merchandise reconciliation.

## 6. Transactional marketplace operations

The SQL currently supplies supporting tables and boundaries. The following procedures and server endpoints must be implemented and tested before the schema can be considered complete.

### 6.1 Checkout and order creation

- Browser submits product IDs, quantities, delivery/collection choice and an idempotency key; it never supplies authoritative prices, creator IDs, commission rates or totals.
- Server validates published product, active creator, current price, available stock, allowed quantity and delivery coverage.
- Lock inventory rows in deterministic product-ID order to avoid deadlocks; verify available quantity and create reservations with expiry.
- Create one parent order, one creator suborder per creator, immutable item/price/commission snapshots and checkout-idempotency record in one transaction.
- Reject reuse of the same idempotency key with a different canonical request hash.
- Do not initiate a Paystack charge until the order and reservation transaction commits.
- Shipping/delivery fees, discounts, tax treatment (if applicable), cancellation window and reservation expiry must be specified before implementation; do not invent amounts.

### 6.2 Paystack payment and webhook

- Use a new marketplace Edge Function and a separate reference namespace/metadata discriminator. Do not modify or route through the existing `club-shop` function.
- Keep Paystack secret keys server-side only.
- Verify webhook signature and then verify transaction status server-side against the exact reference, expected amount, KES currency and intended parent order.
- Enforce unique provider reference and provider event identity; persist payload hash and processing outcome.
- Finalize in one database transaction: mark payment verified, mark parent order paid, commit stock reservations, write stock sale events, and post pending creator ledger entries using immutable checkout snapshots.
- A duplicate webhook returns the already-finalized outcome and creates no second payment, stock movement, sale, ledger entry or notification.
- Amount/currency/reference mismatch, failed/pending status, invalid signature or unknown reference must not finalize.
- Refunds and disputes are separate verified compensating operations, not edits to old ledger/payment history.

### 6.3 Inventory

- Available stock = on-hand less active reservations.
- Reservation, release, expiry and sale movements must be idempotent and append-only.
- Expired/failed unpaid orders release reservations through a server worker and record release events.
- Payment finalization converts a valid reservation to a sale exactly once.
- Returns/restocks require a verified operations action and compensating inventory event.
- Concurrency tests must prove no overselling under simultaneous checkout attempts.

### 6.4 Fulfilment and customer tracking

- Creator can advance only its own suborder through allowed transitions.
- Every transition appends actor, old/new status, timestamp, reason and evidence reference.
- Production completion is a distinct, evidence-backed event recorded when the creator has finished making/preparing the order and it is ready for handoff. It moves the creator suborder to `ready`.
- Delivery/collection confirmation remains a separate later event for customer tracking and review eligibility; it is not a cashout prerequisite.
- Parent order progress is derived from all creator suborders; partial fulfilment is represented accurately.
- Cross-creator exceptions, refunds, overrides and disputed delivery are operations-only and audited.
- Customer receives only a privacy-safe projection of their own order and suborder progress.

### 6.5 Creator ledger and payout eligibility

- Ledger is append-only; corrections use compensating entries.
- Verified payment creates pending earnings from frozen order-item and commission snapshots.
- Earnings become payout-eligible when BOTH conditions are met: (1) customer payment is verified, and (2) the creator marks production complete through the audited production-completion operation. The creator suborder moves to `ready` at this point.
- Delivery or collection confirmation is not required for cashout eligibility. It remains a separate fulfilment/customer-tracking milestone and a prerequisite for verified-purchase product reviews.
- The production-completion operation must refuse cashout release while the latest refund/dispute or reconciliation clearance state is on hold. A later refund, dispute, return or chargeback places affected earnings on hold or reverses them through compensating ledger entries.
- Paid but not production-complete earnings remain pending. Unpaid orders never unlock earnings. Dispatch alone does not trigger eligibility; the explicit production-completion event does.
- Refund, dispute, failed delivery, return and chargeback create holds or compensating entries.
- Payout batches allocate each eligible ledger entry once; approval locks the batch and later corrections use new entries.
- Payout cycles target the 15th and actual month-end. Cutoff, minimum payout, payout method and holiday/weekend handling remain configurable.
- Do not represent Paystack as escrow or automatic split settlement. Payouts remain separately reconciled unless provider capabilities and compliance are independently confirmed.

### 6.6 Transactional outbox

- Payment/fulfilment transactions enqueue opaque event IDs in `kp_marketplace_outbox` within the same transaction.
- A worker sends email/SMS/WhatsApp or in-app notices after commit.
- Outbox delivery is retryable and deduplicated; delivery failure must not roll back a paid order.
- Avoid storing PII or full provider payloads in outbox rows.

## 7. Customer catalogue, ratings and discovery

- Anonymous catalogue reads must use a reviewed public-safe projection exposing only published products from active creators.
- Do not grant anonymous users direct access to creator, inventory, order, payment or raw review tables.
- Customer order access must be a separate safe projection/tokenized lookup; creator members must not read parent-order customer data for other creators.
- Reviews require verified payment, customer ownership of the exact order line, confirmed delivery/collection, and clear refund/dispute/reconciliation status.
- One review per purchased order line; a later purchase creates a separate eligible line.
- Prevent creator self-rating. Public review projections must not expose Auth UUID, email, phone or order item IDs.
- Recommended/top-rated ranking uses confidence-adjusted ratings, verified sales velocity, freshness, relevance and availability; not raw average stars alone.
- Supported filters/sorts remain as defined in `creator-discovery-and-rls-test-plan.md`.

## 8. Security and validation requirements

### 8.1 Database and API boundaries

- RLS enabled on all marketplace tables; grants are separately minimized.
- Private provisioning/import/payment helpers use fixed search paths, explicit authorization and narrowly scoped execute grants.
- No client writes to payments, webhooks, commission rules, ledger, payout allocation, migration maps, migration results, reservations, outbox or provisioning evidence.
- No service-role or Paystack secret in browser code.
- Views must use `security_invoker=true` where appropriate and expose only safe columns.
- Storage policies must scope product images to creator ownership for uploads and public reads only for approved product media.
- Admin bootstrap, creator activation, payout approval, refund and manual reconciliation require audited privileged workflows.
- Review exposed schemas, default privileges, sequence grants, function EXECUTE grants, SECURITY DEFINER ownership/search paths, triggers, FK/index coverage and Storage policies.

### 8.2 Required isolated test identities

Use an isolated local/test Supabase environment, not production:
- Creator A and Creator B with separate Auth identities and products;
- customer with a paid delivered order and a paid undelivered order;
- marketplace superadmin and operations-only user;
- anonymous session;
- suspended/revoked creator member.

Required tests:
- creator A cannot read/change creator B data, including IDOR attempts;
- no client can write payment, webhook, ledger, payout, source mapping, migration, reservation or admin records;
- non-superadmin cannot provision/activate a creator;
- unverified owner evidence or missing owner membership blocks activation;
- duplicate checkout key and duplicate webhook do not duplicate effects;
- same idempotency key with different request hash is rejected;
- concurrent stock reservations cannot oversell;
- unpaid/expired checkout releases stock exactly once;
- paid + production-complete + cleared creator order becomes payout-eligible before delivery; paid but production-incomplete remains pending;
- unpaid orders never unlock earnings; dispatch without a production-completion event does not unlock earnings;
- refunds/disputes/reconciliation holds block or reverse eligibility through append-only events and compensating ledger entries;
- imported historical payments never create ledger earnings or trigger stock deductions;
- customer sees only own safe order projection;
- public catalogue/reviews reveal no private data;
- migration rerun is idempotent and changed source hashes are conflicts.

## 9. Release gates and explicit approvals

**Gate A — source inventory:** Full source DDL, constraints, indexes, RLS, grants, triggers, RPCs, Storage policies, representative records and current URL dependencies reviewed. Existing production inspection to date is partial.

**Gate B — foundation:** Revised schema reviewed; all server operations and safe projections implemented; role/grant/RLS review complete.

**Gate C — isolated validation:** SQL parsed/applied only in isolated test environment; automated isolation, payment, concurrency, idempotency and migration rehearsal pass; reports reviewed.

**Gate D — production approval:** Separate explicit approval for each of:
1. production schema migration;
2. creator provisioning and owner assignment;
3. historical import;
4. new marketplace Edge Function deployment and Paystack webhook setup;
5. website routing and merchandise cutover.

No approval for one item implies approval for the others.

**Gate E — cutover:** Briefly freeze/queue legacy merchandise writes for final reconciliation, without interrupting donations; import; reconcile; verify marketplace checkout; switch links; retain old tables, function, secrets, storage and legacy order lookup for the agreed rollback window.

## 10. Current execution status

- Repository review drafts updated on the feature branch.
- The consolidated SQL now includes creator provisioning primitives, source mapping/audit tables, checkout idempotency, stock reservations and an outbox.
- This is static authoring only. SQL has not been parsed or applied, no pgTAP tests have run, and no isolated Supabase project is connected.
- Production has not been modified.
- Existing `club-shop`, Paystack/Turnstile configuration, customer records, shop data, donations, Auth identities and Storage objects have not been changed.
- The new checkout/payment/fulfilment/ledger procedures, safe projections, storage policies, admin bootstrap and migration importer remain implementation and validation blockers.
