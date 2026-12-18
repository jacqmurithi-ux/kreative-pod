# KREATIVE POD marketplace transaction migration — release package

## Scope and production compatibility

Migration: `20261218000600_kp_marketplace_transactions.sql`

This is an additive transaction layer for the production creator/catalogue schema. It references, and does not recreate or rename:

- `public.kp_creators(id, status)`
- `public.kp_creator_members(creator_id, user_id, membership_role, status)`
- `public.kp_products(id, creator_id, title, price_kes, status)`
- `public.kp_product_variants(id, product_id, creator_id, size_label, color_label, attributes, price_override_kes)`
- `public.kp_variant_inventory(variant_id, quantity_on_hand, quantity_reserved)`
- `private.kp_marketplace_admins(user_id, role, active)`
- `private.kp_marketplace_audit(actor_user_id, action, entity_type, entity_id, details)`
- `private.kp_inventory_events(variant_id, event_type, quantity_delta, reference_type, reference_id, actor_user_id, reason)`
- `private.kp_is_marketplace_admin()` and `private.kp_is_creator_member(uuid)`

It creates only marketplace transaction/payment/reconciliation/operations tables. It does not create a second creator, product, variant, inventory, administrator or audit registry. It does not touch any `shop_*` or `club-shop` objects.

## Transaction boundaries

- Checkout RPC is service-role-only. It validates published product + active creator + live variant, calculates prices server-side, locks variant and inventory rows in deterministic UUID order, reserves stock in one database transaction, creates per-creator suborders, snapshots product/variant details and creates a unique Paystack reference.
- Paystack webhook HMAC is checked in the Edge Function, then Paystack's verify endpoint is called. The verified reference, amount in minor units and KES currency are checked again in the database. A unique webhook key plus row lock makes webhook processing idempotent.
- Payment settlement checks all reservations before consuming any stock. Mismatches/late payments are written to reconciliation and alert outbox; no silent inventory repair occurs.
- Cancellation and expiry release reservations atomically and record inventory events.
- Reconciliation reads/actions use the existing private marketplace-admin helper and write to the existing private audit table. Refund authorizer and confirmer must be different admin users; provider refund execution remains a separately authorized manual operation.
- Alert delivery uses leased outbox rows, retry backoff, dead-letter status and lease tokens. Scheduler run keys and persisted run records make invocations inspectable.

## Functions and required secrets

| Function | JWT gateway | Additional control |
|---|---|---|
| checkout | Off | User session validated for signed-in customers; guest checkout is allowed; webhook requires Paystack signature and provider verification |
| checkout-expiry | Off | `KP_EXPIRY_JOB_SECRET` bearer token |\n| checkout-expiry-watchdog | Off | `KP_EXPIRY_WATCHDOG_SECRET` bearer token |
| ops-alert-delivery | Off | `KP_ALERT_JOB_SECRET` bearer token |
| reconciliation | On | Authenticated session plus `private.kp_is_marketplace_admin()` |

Checkout also requires `SUPABASE_URL`, service-role/secret key, `PAYSTACK_SECRET_KEY`, and the allowed origin. Alert delivery requires `KP_OPS_ALERT_WEBHOOK_URL`; optional receiver auth uses `KP_OPS_ALERT_WEBHOOK_SECRET`. The watchdog checks persisted scheduler successes and expired-order backlog independently of the expiry runner. Never place service-role or Paystack secrets in browser files.

No production secrets, scheduler or webhook URLs are configured by this PR.

## PostgreSQL 17.11 verification

Workflow: `.github/workflows/kp-marketplace-pg17.yml`

The workflow starts a fresh `postgres:17.11` service, creates synthetic `auth`, creator, membership, product, variant, inventory and private admin/audit/event structures with the inspected production column contracts, applies the migration, then executes checkout/payment/idempotency/expiry/alert tests and concurrent last-unit reservation tests.

This fixture is intentionally synthetic. It is not a claim that the runner connected to or copied production data. The production database was inspected read-only to derive the contracts. The local test uses no real Paystack credentials and no customer records.

## Rollback and rehearsal

Rollback script: `supabase/rollback/20261218000600_kp_marketplace_transactions.sql`

- Requires explicit session setting `app.kp_allow_marketplace_rollback=yes`.
- Refuses to run while any new transaction/operations table contains rows.
- Drops only objects created by this migration.
- Does not drop or truncate creator/catalogue tables, private administrator/audit/inventory tables, legacy shop, donations, existing Paystack data or club functions.

CI cleans only synthetic order-linked audit/inventory events, executes the guarded rollback, asserts all original baseline relations remain and all new relations are absent, then reapplies the migration. This is a local rollback rehearsal, not a production rollback.

## Explicit release gates still outside this PR

- Paystack test-mode payment and refund rehearsal using an isolated provider test transaction and independent three-person review.
- Deployment and rollback rehearsal against an approved disposable Supabase project matching the connected production baseline.
- Independent external alert receiver recovery and operational owner/SLA confirmation.
- Production migration and Edge Function deployment authorization.
- Production scheduler, Paystack webhook and secrets configuration.
- Creator earnings/payout policy and release remain disabled until separate finance/fulfilment verification.

**No production migration, Edge Function deployment, secret update, scheduler change, checkout activation or payout activation is part of this PR.**
