# KREATIVE POD 2.0 — checkout contract

## Trust boundary
The browser sends only a variant UUID and quantity per cart line plus customer email. It never sends a trusted price, product title, creator ID, order total, payment status or stock quantity. The checkout Edge Function validates any bearer token using Supabase Auth, then calls the service-only database RPC.

## Order creation
`kp_create_checkout` validates published product and active variant status, locks inventory rows in stable UUID order, checks available stock, derives prices from database rows, reserves inventory, groups order items by creator, and writes a single parent order with creator suborders and a Paystack payment attempt in one PostgreSQL transaction.

## Paystack
The Edge Function initializes the transaction server-side using KES minor units (KES amount × 100). The secret key exists only in Edge Function secrets. The browser receives only the authorization URL and redirects to Paystack. `PAYSTACK_API_BASE_URL` is configurable for isolated tests and defaults to `https://api.paystack.co`; use a controlled local HTTP endpoint in CI, never a live account.

The webhook accepts Paystack's timestamped `Paystack-Signature` HMAC-SHA512 header (300-second replay window) or legacy `x-paystack-signature` while legacy integration remains enabled. It then calls Paystack's transaction verification API and checks reference, success status, currency and exact amount against the stored attempt before finalizing the order.

## Idempotency and inventory
Payment finalization locks the payment attempt and is idempotent for a succeeded reference. Successful payment decrements on-hand and reserved stock. Failed Paystack initialization releases reservations and cancels unpaid parent/creator orders, including connection errors and request timeouts. A Paystack verification outage returns a retryable 503 and never finalizes the order; definitive verification mismatches return 409.

## Required secrets (development only)
- `PAYSTACK_SECRET_KEY`: Paystack test secret.
- `PAYSTACK_WEBHOOK_SECRET`: test webhook signing secret beginning `whsec_` (recommended).
- `KP_ALLOWED_ORIGIN`: exact development storefront origin.
- `KP_CHECKOUT_CALLBACK_URL`: development checkout return page.
- Supabase local Edge Function runtime supplies `SUPABASE_URL` and service role/secret key.

Never commit secrets or set them on the live Timau Union FC project. This code is not deployed.

## Outstanding before accepting real payments
- Add timeout/expiry job to release abandoned reservations after a defined window.
- Add customer address and delivery quote flow; current delivery charge defaults to zero.
- Add reconciliation for late successful payments after cancellation/expiry.
- Add integration tests for duplicate webhooks, signature replay, wrong amount/currency, Paystack timeout, and concurrent last-unit checkout.
- Test in isolated Supabase local stack with Paystack test mode before any deployment.
