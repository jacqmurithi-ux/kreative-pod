# KREATIVE POD 2.0 — Fresh Build Specification

**Status:** Active rebuild foundation  
**Branch:** `rebuild/kreative-pod-v2`  
**Starting point:** `main` (clean baseline)  
**Product source:** Reusable requirements and selected UI assets from PR #1  
**Production rule:** Existing Timau Union FC shop and production Supabase project remain untouched until a separately approved, rehearsed migration.

## 1. Decision and scope

KREATIVE POD 2.0 is a clean, integrated frontend-and-backend implementation. PR #1 is a reference library, not a release candidate. Reuse proven product requirements, visual assets, static layouts and isolated code after review. Do not copy its unverified release SQL, broad object-creation patterns, incomplete migration package or claims of production readiness.

There is one marketplace, one shared catalogue, one cart and one customer checkout. Creators have private workspaces and creator-attributed fulfilment sub-orders; customers see one parent order with independently progressing items.

## 2. Product rules that are fixed

- Brand: KREATIVE POD — “Union for creators”; Timau Union FC is the founding creator/launch partner, not a second shop.
- Hosting: GitHub Pages; frontend: semantic HTML, CSS and vanilla JavaScript; no Vercel dependency.
- Backend: Supabase Postgres, Auth, Storage and Edge Functions.
- Currency: KES; business timezone: Africa/Nairobi.
- Creator applications are open and manually approved.
- Customers may check out as guests; optional customer accounts use email/password.
- One cart may contain products from multiple approved creators.
- Creator share links open creator-first, then rank that creator's products before the wider catalogue.
- Discovery supports search, categories, popular, best sellers, top rated, most reviewed, availability and price filters.
- Product inventory is variant-level. Never collapse variant quantities into a single stock figure or discard unallocated legacy stock.
- Verified reviews require a paid order and confirmed pickup/delivery.
- Paystack payment is server-verified; webhook processing is signature-checked and idempotent. A browser redirect is never proof of payment.
- Creator balances are auditable ledger records, not escrow and not proof of automatic split settlement.
- Payout cycles are the 15th and actual month-end. Eligibility requires verified payment, production completion and cleared refund/dispute/reconciliation holds. Batch cutoff, approval and transfer/reconciliation are explicit.
- Support-the-team donations remain separate from creator earnings, displayed in a collapsed details area near the marketplace homepage bottom.
- Existing club shop products, variants, stock, orders, payment references, Paystack evidence, customer accounts, fulfilment history and donations must be preserved through any later migration.

## 3. Reusable PR #1 assets

Subject to file-by-file review and tests:
- Public marketplace shell and responsive design direction in `index.html` and `assets/`.
- Creator workspace visual layout in `creator/dashboard.html` and `creator/dashboard.css`.
- Navigation and view concepts: Overview; Sales & Earnings; Payouts; Orders & Fulfilment; Products & Inventory; Performance.
- Product discovery controls, creator-first entry, product share-link concept and KES/Africa-Nairobi presentation.
- README requirements for shared cart, parent orders, creator sub-orders, ledger, verified payment, payout projections and fulfilment events.

Not reusable without redesign/rewrite:
- Candidate SQL and release include manifest; any migration that assumes production columns, relations, ownership or ACLs.
- Code that depends on unverified table/function contracts or weak client-side authorization.
- Old release gate claims as proof that this new branch has passed tests.

## 4. Architecture and trust boundaries

### Public frontend
- Public pages: home/catalogue, product detail, creator profile, application, cart/checkout, order status, policies/help.
- Private pages: customer account/order history, creator workspace, operations/admin workspace.
- Frontend contains only the Supabase publishable/anon key. Never expose service-role keys, Paystack secret keys or privileged credentials.
- UI permissions are convenience only; every sensitive operation is enforced server-side and by database authorization.

### Backend modules
1. Identity and access: profiles, customer identity, creator applications, memberships, roles and approval audit.
2. Catalogue: creators, categories, products, product media, variants, variant inventory and publication review.
3. Commerce: carts, parent orders, creator sub-orders, order items, addresses and delivery selections.
4. Payments: payment attempts, provider references, verified webhook events, idempotency and reconciliation.
5. Finance: append-only ledger, commission rules/snapshots, adjustments, payout batches, approvals, transfers and reconciliation.
6. Fulfilment: item/sub-order state machine, dispatch/collection, evidence, delays, returns, cancellations, refunds and disputes.
7. Trust and engagement: verified reviews, notifications, moderation and audit events.
8. Operations: admin roles, exception queues, reports and controlled support workflows.

### Authorization
- Exposed tables use RLS with explicit least-privilege policies.
- Creator access derives from authenticated identity and active creator membership, never user-editable metadata.
- Creators see only their own catalogue, assigned fulfilment and own financial data.
- Customer access is limited to their own account/orders; guest order access uses an explicit secure claim mechanism.
- Marketplace-wide access is restricted to separately provisioned operations roles with audit trails.
- Privileged functions use a fixed search_path, narrow grants, validated caller identity and server-side checks. No blanket grants/revokes.

## 5. Build sequence and acceptance gates

### Gate 0 — clean foundation
- Record source branch and PR #1 reuse inventory.
- Establish folder structure, environment example without secrets, lint/syntax checks and GitHub Actions.
- Keep the old shop and production Supabase read-only.
**Pass:** clean branch; documented architecture; CI runs on this exact commit.

### Gate 1 — frontend shell
- Responsive marketplace homepage, navigation, catalogue/search/filter states, creator cards, product details, cart and donation details section.
- Customer account and creator workspace shells with honest loading/empty/error states.
**Pass:** mobile/desktop checks, accessible forms/navigation, no dead links, JS syntax checks.

### Gate 2 — backend foundation
- Canonical greenfield schema, migrations, seed fixtures, RLS and policy tests in local/disposable PostgreSQL/Supabase-compatible test environment.
- Document every table, key, relationship, state transition and authorization matrix.
**Pass:** migrations apply from empty DB; rollback/recreate tests; adversarial cross-creator/customer access tests pass.

### Gate 3 — identity and creator onboarding
- Email/password customer sign-in, guest checkout identity claim, creator application and manual approval, creator membership and session handling.
**Pass:** unauthenticated, customer, creator, manager and operations roles tested for allowed and denied actions.

### Gate 4 — catalogue and inventory
- Creator/product CRUD, review/approval, product media, variants, stock reservation and concurrency protection.
**Pass:** variant stock never oversells under concurrent checkout; reserved/available/unallocated quantities reconcile.

### Gate 5 — cart, checkout and payments
- Multi-creator cart, shipping calculation, order snapshot, Paystack initiation, verified webhook, idempotency and late/duplicate event handling.
**Pass:** no paid state without server verification; duplicate/reordered events do not duplicate orders, stock deductions or ledger entries.

### Gate 6 — creator operations and customer tracking
- Parent order + creator sub-orders, independent item states, dispatch/collection evidence, customer timeline, exception handling and notifications.
**Pass:** partial fulfilment remains accurate; creators cannot update another creator's work; parent completion is derived correctly.

### Gate 7 — ledger and payouts
- Immutable ledger, commission snapshots, refunds/adjustments, eligibility holds, 15th/month-end batches, approvals, transfer references and reconciliation.
**Pass:** every balance is traceable; one ledger entry cannot be paid twice; incomplete production is ineligible.

### Gate 8 — launch readiness and migration
- Security review, performance/accessibility checks, backup/restore, migration rehearsal from a read-only source snapshot, reconciliation and rollback/cutover runbook.
**Pass:** independent sign-off on exact commit and exact migration package. Only then request explicit production authorization.

## 6. Data and deployment safety

- Development uses a clean, isolated schema and disposable test data. Do not point migrations at the live project during iteration.
- Existing production project `owvvimydkjsjlrmnzvdi` is not a scratch database.
- Never drop, truncate, reset, recreate, overwrite or rename live tables, functions, buckets, Auth users, payment records or shop data as part of a “fresh build”.
- Do not delete Supabase migrations or database objects simply to make the new build appear clean.
- Keep the existing `club-shop` Edge Function, Paystack webhook, club-shop tables, customer authentication and public shop operating unchanged.
- Any future production integration is additive, namespaced, reviewed against a fresh read-only baseline, rehearsed and explicitly approved.
- No paid Supabase branch/project and no new test accounts without separate approval.
- PR #9 remains untouched. PR #1 remains available as historical source material until the new build has passed its gates.

## 7. Definition of done

A feature is done only when its frontend, backend contract, authorization, error/loading states, tests and documentation agree. A committed test is not an executed test. Every report names the exact commit, actual workflow/run, test scope and result. No production readiness claim is made from static checks or disposable PostgreSQL tests alone.
