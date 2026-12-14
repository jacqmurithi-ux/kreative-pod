# Production schema reconnaissance and KREATIVE POD foundation alignment

Status: read-only inspection report and implementation guidance. No production schema changes were made.
Project: `owvvimydkjsjlrmnzvdi` (Timau Union FC Supabase project), PostgreSQL 17.11.
Repository branch: `feat/creator-workspace-supabase-foundation`.

## Verified production facts

- Project status: `ACTIVE_HEALTHY`; PostgreSQL major version 17.
- Existing schemas: `public`, `private`, `auth`.
- Existing private identity/role tables:
  - `private.user_profiles(user_id, display_name, created_at, updated_at)`
  - `private.role_assignments(id, user_id, role_key, active, assigned_at, assigned_by, revoked_at, revoked_by, reason)`
  - `private.platform_admins(user_id, active, created_at, created_by, disabled_at, disabled_by)`
- The existing club role assignment constraint permits only the current club role vocabulary (chairman, vice_chairman, secretary, team_manager, treasurer, coach, sponsor_lead, sponsor, media_team). Do not add creator roles to this table or repurpose it.
- Existing club platform admins are managed separately in `private.platform_admins`. Do not assume every club admin is automatically a marketplace administrator.
- Existing shop tables are in `public`: `shop_products`, `shop_orders`, `shop_order_items`, `shop_payments`, `shop_stock_movements`, `shop_fulfillment_events`, `shop_hero_collages`, and `shop_kenya_public_holidays`. These are outside the KREATIVE POD schema boundary.
- Shop product/order/payment columns use names and types specific to the club shop (for example, `price_kes`/numeric, `amount_kes`/numeric, order/payment references). KREATIVE POD must not reuse these records or infer marketplace accounting from them.
- No `kp_*` marketplace tables were found in the inspected schema inventory.
- The existing `private.shop_can_manage()` and other shop functions are security-definer helpers for the club shop. They must not be used for creator authorization.
- PostgreSQL 17 supports `security_invoker = true` views, but each view still needs appropriate underlying grants and RLS.

## Important existing security advisory — separate from marketplace work

The schema inventory reports `private.shop_checkout_rate_limits` with RLS disabled. Supabase's advisory marks this critical because rows are exposed to roles with table privileges. This object belongs to the existing club-shop checkout path and is explicitly out of scope for the KREATIVE POD foundation.

Do not automatically enable RLS: the current checkout function may rely on privileged access, and enabling RLS without a designed policy can break checkout. The club-shop owner should separately review effective grants, function ownership/privileges and the intended access path, then approve a dedicated remediation. This report does not change it.

## Required alignment changes to the KREATIVE POD SQL draft

1. **Namespace and ownership**
   - Keep all marketplace relations explicitly `kp_*`; do not alter club role tables, club shop tables or club-shop functions.
   - Keep creator authorization in a dedicated `kp_creator_members` mapping keyed by `auth.users.id`; never infer creator access from club role names, user metadata or shop manager status.
   - Provision marketplace admins through a separately controlled process. A club platform-admin record must not silently grant marketplace finance/operations access.

2. **RLS and grants**
   - Treat RLS and SQL privileges as separate gates. The current draft grants broad table DML on creator/product tables; narrow this to the minimum required operations and move state transitions to guarded server-side procedures.
   - Do not grant direct creator writes to membership, inventory quantities/events, orders, fulfilment events, payments, webhooks, commission rules, ledger, payout records, reviews moderation fields or delivery confirmations.
   - Add explicit policies and grants for the intended customer-safe order projection and public catalogue projection; do not expose parent order or raw payment tables directly.
   - Ensure every UPDATE policy has both `USING` and `WITH CHECK`, and prevent reassignment of `creator_id` even for an otherwise valid creator-owned row.
   - Keep private helper functions in `private`, set a fixed empty search path and fully qualify relations. Review every SECURITY DEFINER function's owner, grants and auth checks; do not create public callable privileged functions.

3. **Order and inventory integrity**
   - Use composite foreign keys so an order item can only reference a product belonging to the same creator as its creator sub-order.
   - Freeze product, creator, price, commission-rule/version and fee snapshots on the order line.
   - Reserve, release and deduct inventory in one server-side transaction with row locking and idempotency. A client must never update stock counts directly.
   - Model parent order state as a derived projection of creator sub-orders; creators update only their own sub-order through validated transitions.

4. **Payments and ledger**
   - Keep payment/webhook processing server-only. Verify provider signature and independently verified amount, currency, reference and status before recording success.
   - Enforce unique provider event IDs and provider references; make every downstream effect idempotent in one transaction.
   - Ledger rows must be append-only, with database-enforced UPDATE/DELETE prevention and corrections represented by compensating entries.
   - Payment verification creates pending creator earnings. Only confirmed delivery/collection plus cleared refund, dispute and reconciliation checks can move amounts to available. Dispatch alone never qualifies.
   - Payout allocation must atomically lock eligible ledger rows, allocate each row once, and preserve immutable approved batches/transfers.

5. **Reviews and discovery**
   - The current draft's review INSERT policy is not a sufficient proof of eligibility. Replace direct client inserts with a guarded operation that verifies the authenticated customer owns the order line, the line's product matches the reviewed product, the associated parent payment is verified, the creator sub-order is delivered/collected, refund/dispute/reconciliation checks are clear, and the reviewer is not a member of that product's creator.
   - Retain one review per purchased order line; a later distinct order line permits a later review.
   - Do not trust client-supplied `verified_purchase`, customer ID, moderation state or creator ID.
   - Public rating aggregates must include only visible, verified-purchase reviews and avoid leaking reviewer identifiers.
   - Recommended/top-rated ranking should use a confidence-adjusted score, with verified sales velocity, relevance, freshness and stock availability as separate inputs. Paid placements must be labelled.

## Security test expansion required before release

Run only in a local isolated database or a separately approved free development project—not in production. Do not insert fixtures into production.

Use real JWT subject claims for at least Creator A, Creator B, a customer, an anonymous caller and a marketplace operations user. Tests should cover:

- Creator A/B symmetric read and write isolation for products, inventory, sub-orders, line items, fulfilment history, ledger and payout items.
- IDOR attempts using another creator's UUID, including attempts to reassign an owned product's `creator_id`.
- Suspended/revoked memberships and a user with multiple explicitly granted creator memberships.
- Direct forbidden INSERT/UPDATE/DELETE against membership, inventory/event history, order/payment/webhook, commission, ledger, payout, delivery confirmation and moderation records.
- Customer access limited to their own customer-safe order projection; no creator ledger, raw payment or another customer's order access.
- Review attempts for unpaid orders, another customer's line, a product mismatch, dispatch-only status, failed delivery, refund/dispute hold, uncleared reconciliation, creator self-rating and duplicate order-line review.
- Duplicate provider events and retries produce one payment effect, one inventory deduction and one ledger posting (test with fake provider fixtures only in isolated environment).
- Ledger/event UPDATE and DELETE attempts fail; corrections require compensating entries.
- Admin membership cannot be self-assigned; club admin/treasurer/manager roles do not automatically grant marketplace privileges.
- Anonymous catalogue reads reveal only published products for active creators and public-safe fields; no private data, draft products or hidden reviews.
- Views are checked for `security_invoker`, and schema/table/function GRANTs are checked separately from RLS.

## Current execution status

- Completed: read-only project, table/column, migration-history and selected policy/function/constraint inspection.
- Not performed: DDL, data writes, migration application, test fixture creation, pgTAP execution, advisor remediation or Edge Function changes.
- The existing SQL and pgTAP files remain review drafts, not validated migrations/tests. Local Supabase CLI, Docker and psql were not available in the earlier environment check; no claim of local execution is made.
- Next engineering action: revise the review SQL and pgTAP fixtures against this report, then validate in an isolated free environment. If only the main production project is available, continue with read-only inspection and code review; do not run write tests there.
