# KREATIVE POD 2.0 — checkout contract

## Trust boundary
The browser sends only a variant UUID and quantity per cart line plus customer email. It never sends a trusted price, product title, creator ID, order total, payment status or stock quantity. The checkout Edge Function validates any bearer token using Supabase Auth, then calls the service-only database RPC.

## Order creation
`kp_create_checkout` validates published product and active variant status, locks inventory rows in stable UUID order, checks available stock, derives prices from database rows, reserves inventory, groups order items by creator, and writes a single parent order with creator suborders and a Paystack payment attempt in one PostgreSQL transaction.

## Paystack
The Edge Function initializes the transaction server-side using KES minor units (KES amount × 100). The secret key exists only in Edge Function secrets. The browser receives only the authorization URL and redirects to Paystack. `PAYSTACK_API_BASE_URL` is configurable for isolated tests and defaults to `https://api.paystack.co`; use a controlled local HTTP endpoint in CI, never a live account.

The webhook accepts Paystack's timestamped `Paystack-Signature` HMAC-SHA512 header (300-second replay window) or legacy `x-paystack-signature` while legacy integration remains enabled. It then calls Paystack's transaction verification API and checks reference, success status, currency and exact amount against the stored attempt before finalizing the order.

## Idempotency, expiry and reconciliation
Payment finalization locks the payment attempt and is idempotent for both ordinary and late successes. A successful payment before expiry decrements on-hand and reserved stock exactly once. Failed Paystack initialization releases reservations and cancels unpaid parent/creator orders, including connection errors and request timeouts. A Paystack verification outage returns a retryable 503 and never finalizes the order; definitive verification mismatches return 409.

Each payment attempt expires 15 minutes after creation by default. The service-only `kp_expire_unpaid_checkouts(p_limit)` worker locks eligible attempts with `SKIP LOCKED`, marks them expired, cancels unpaid parent/creator orders, and releases each variant reservation atomically. The `checkout-expiry` Edge Function exposes this worker only to callers presenting the `KP_EXPIRY_JOB_SECRET` bearer token; configure a trusted scheduler to invoke it periodically (recommended every minute). The worker is implemented and CI-tested, but no production schedule or Edge Function deployment is configured in this branch.

If Paystack later verifies a successful charge for an expired, abandoned or failed attempt, the payment attempt becomes `late_succeeded` and one `kp_payment_reconciliations` case is created. The cancelled order stays cancelled and released stock is not consumed or re-reserved automatically. This intentionally requires finance/operations review to choose a refund or an explicitly authorized fulfilment recovery. Duplicate late-success webhooks do not create duplicate cases. No automatic refund or fulfilment action is performed.

## Audited reconciliation workflow

The `reconciliation` Edge Function verifies a signed-in Supabase user and delegates all authorisation to the database RPCs. The browser console is `/admin/reconciliation.html`; creator membership alone does not grant access. The queue is visible only to `finance`, `operations` and `superadmin` marketplace roles. Support and ordinary customers cannot list cases or invoke resolution actions.

Every case must first be taken for review by a finance or operations administrator. Refunds require a different finance administrator to authorise the refund, followed by a third action from another finance administrator confirming completion with a unique Paystack refund reference. The actual full refund must be executed and independently checked in the Paystack dashboard before the completion action; this branch does not call the Paystack refund API and never claims a refund merely because it was authorised. Confirmation records the Paystack refund reference and atomically marks the payment attempt reversed plus the parent and creator orders refunded.

Late-payment fulfilment requires an operations reviewer and a different operations approver. The database locks the cancelled order and all affected variant inventory in stable order, rechecks available stock, consumes stock atomically, and only then changes the parent and creator orders to paid. If stock is unavailable, the transaction fails without changing the order or case. The action authorises the order to re-enter fulfilment; it does not mark goods delivered.

Each successful transition appends an immutable `kp_payment_reconciliation_events` record and a global `kp_audit_events` record with actor, role, action, prior/new status, note and (for refund confirmation) provider refund reference. Direct browser writes to the case, audit or financial tables are not granted. Database RPCs enforce role, state-transition and distinct-actor requirements even if the UI is bypassed.

The local integration suite tests queue visibility, role denial, reviewer/approver separation, required refund reference, audit immutability, stock-insufficient rollback, and successful fulfilment recovery. The UI and RPCs are not production deployed.

## Required secrets (development only)
- `PAYSTACK_SECRET_KEY`: Paystack test secret.
- `PAYSTACK_WEBHOOK_SECRET`: test webhook signing secret beginning `whsec_` (recommended).
- `KP_ALLOWED_ORIGIN`: exact development storefront origin.
- `KP_CHECKOUT_CALLBACK_URL`: development checkout return page.
- Supabase local Edge Function runtime supplies `SUPABASE_URL` and service role/secret key.

Never commit secrets or set them on the live Timau Union FC project. This code is not deployed.

## Outstanding before accepting real payments
- Configure and verify a trusted recurring invocation of `checkout-expiry` after deployment; CI only tests the worker and its authenticated handler.
- Add customer address and delivery quote flow; current delivery charge defaults to zero.
- Configure and verify a trusted recurring invocation of `checkout-expiry` after deployment; CI only tests the worker and its authenticated handler.
- Complete a deployed-but-isolated Supabase/Paystack test-mode rehearsal, including scheduler execution and operational alerting, before any live deployment.
- Run a deployed-but-isolated Supabase/Paystack test-mode rehearsal, including scheduler execution and operational alerting, before any live deployment.
