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
- Build a restricted finance/operations review interface and audited resolution workflow for reconciliation cases; refunds and fulfilment must remain manual until that workflow is approved and tested.
- Run a deployed-but-isolated Supabase/Paystack test-mode rehearsal, including scheduler execution and operational alerting, before any live deployment.
