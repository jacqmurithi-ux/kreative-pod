# KREATIVE POD — Operations Kernel Implementation Status

**Status:** Partial implementation in feature branch; review-only; not approved for production.

## Added in this stage

- `supabase/review/20261214_kp_operations_kernel.review.sql`
  - Checkout idempotency scoped by a server-computed customer scope hash.
  - Server-side price calculation from published products.
  - Stable product/inventory locking order.
  - One parent order with creator-specific suborders and immutable item snapshots.
  - 20-minute inventory reservations.
  - Paystack payment state events and transactional stock commitment after verified payment.
  - Pending creator ledger entries using the commission rate snapshot.
- `supabase/review/20261214_kp_operations_event_guards.review.sql`
  - Append-only protection for new event streams.
  - Blocks automatic payment-state transitions once an order has left pending; conflicting/late events require reconciliation rather than silently changing stock or earnings.
- `supabase/review/20261214_kp_reservation_expiry.review.sql`
  - Worker procedure to release expired reservations without reducing on-hand stock.
- `supabase/review/20261214_kp_service_rpc_wrappers.review.sql`
  - Public PostgREST RPC wrappers executable only by `service_role`.
- `supabase/functions/kp-marketplace/index.ts`
  - Separate marketplace checkout initialization, Cloudflare Turnstile verification, Paystack signature verification, server-side transaction verification, and payment finalization.
  - Uses dedicated `KP_*` secrets and a distinct `KP_` payment-reference namespace.
  - Does not modify or call the legacy `club-shop` function.
- `supabase/tests/` and `.github/workflows/kp-database-tests.yml`
  - Disposable PostgreSQL test bootstrap and checkout/payment/RLS tests.
  - Deno type-check of the marketplace Edge Function.

## Latest isolated CI result

GitHub Actions run **49344727388** completed the Deno type-check, applied the review SQL in disposable PostgreSQL, and passed the checkout, payment, inventory, expiry, event immutability, creator product isolation, raw-payment privacy and production-completion cashout tests. The production-completion test verifies that an active dispute hold blocks release, a cleared hold allows paid earnings to become available, and duplicate completion requests do not create duplicate releases.

This is a PostgreSQL 16 compatibility harness with minimal Supabase-like roles and an Auth table. It is not a complete Supabase platform emulator and does not validate Paystack credentials or external webhook delivery.

## Implemented in this stage — production completion eligibility

- `supabase/review/20261214_kp_production_completion_eligibility.review.sql` adds an audited `production_completed` event and a service-role-only operation. The `kp-marketplace` Edge Function verifies the caller's Supabase JWT before forwarding the actor ID to this RPC.
- Creator earnings become available for payout after verified payment AND explicit production completion (`creator_order.status = 'ready'`). Delivery/collection is not required for cashout.
- Paid but production-incomplete earnings remain pending; unpaid orders cannot become available.
- Latest refund/dispute and reconciliation holds block release. A repeated production-completion request is idempotent.
- Delivery/collection remains separate for customer tracking and verified-purchase reviews.

## Not implemented yet — release blockers

1. Full creator fulfilment transition RPCs, delivery/collection confirmation and customer-safe order tracking.
2. Refund, return and dispute reconciliation workflows, including compensating stock and ledger events.
3. Later refund/dispute holds and ledger state transitions after production completion.
4. Payout batch creation, cutoff rules, creator minimums, approval separation, transfer execution and reconciliation.
5. Customer order/account APIs and privacy-safe public catalogue/review projections.
6. Review submission/moderation and confidence-adjusted discovery ranking.
7. Trusted marketplace-admin bootstrap and verified Timau Union FC creator provisioning.
8. Scheduled reservation expiry. The checkout function runs the expiry worker when a new checkout arrives, but a scheduled worker must also be configured before launch.
9. Migration importer, dry-run manifest, legacy shop reconciliation and rollback automation.
10. Supabase-specific integration checks, deployed Edge Function configuration, test Paystack checkout and webhook smoke tests.

## Required Edge Function configuration (not set by this review)

- Supabase-managed: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY`.
- Dedicated marketplace secrets: `KP_PAYSTACK_SECRET_KEY`, `KP_TURNSTILE_SECRET_KEY`.
- Configuration: `KP_CALLBACK_URL`, `KP_ALLOWED_ORIGINS`.

Do not copy the club shop's secret values into new marketplace configuration without a separate deliberate configuration decision. Never expose service-role or Paystack secrets in browser code.

## Production boundary

No SQL from these review files has been applied to `owvvimydkjsjlrmnzvdi`. The new Edge Function has not been deployed. No Paystack secret, webhook, live checkout, product, stock, order, payment, customer record, donation or legacy shop function has been changed. PR #1 remains unmerged.

The next implementation stages must close the release blockers above, expand automated tests, then undergo full SQL/RLS/privilege review. Production migration, legacy data import, Edge Function deployment, routing and cutover each require separate explicit approval.
