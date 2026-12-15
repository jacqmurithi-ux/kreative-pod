# KREATIVE POD — production reconciliation and creator sharing readiness

Status: review artifact only. No production SQL, Edge Function, payment, Storage, Auth or Pages changes are authorized by this document.

Target: Timau Union FC Supabase project `owvvimydkjsjlrmnzvdi`.
Repository branch: `feat/creator-workspace-supabase-foundation`.
Production boundary: preserve the existing `shop_*` tables, `club_donations`, `club-shop` Edge Function, Paystack configuration, Auth users and historical transactions.

## Read-only production baseline

The current read-only schema inventory shows:
- No `kp_*` marketplace tables.
- Existing public `shop_products`, `shop_orders`, `shop_order_items`, `shop_payments`, `shop_stock_movements`, `shop_fulfillment_events`, `shop_hero_collages`, `shop_kenya_public_holidays` and `club_donations`.
- Existing private `user_profiles`, `role_assignments`, `platform_admins`, `account_access` and `shop_checkout_rate_limits`.
- Existing club authorization and shop helpers must not be reused as creator or marketplace-admin authorization.

No production data or schema was changed during this inspection.

## Reconciliation blockers before a production migration can be assembled

1. **Base schema is not a complete deployable foundation.** The consolidated foundation is explicitly marked NOT APPROVED / NOT VALIDATED / DO NOT EXECUTE. It creates the initial tables and RLS, but its own header records missing production procedures, public/customer-safe projections and complete grants/role audit.
2. **The migration is spread across dependent review files.** Foundation, onboarding/migration addendum, operations kernel, event guards, reservation expiry, service RPC wrappers, production completion, media, share attribution, checkout attribution, verified reviews and discovery metrics need one deterministic dependency order and a single reviewed final SQL artifact.
3. **Conflicting policy text must be resolved in the SQL and documentation.** Earlier creator workspace documentation describes payout eligibility after delivery/collection. The later approved product direction is verified payment + creator-confirmed production completion (`ready`), subject to refund/dispute/reconciliation holds. Delivery/collection remains customer tracking and review eligibility, not creator cashout eligibility.
4. **Review defaults and moderation must agree.** The base table's review defaults and later moderation workflow must not permit an unmoderated review to appear in the public rating summary. The final schema must enforce pending moderation on submission and aggregate only visible verified reviews.
5. **Creator provisioning and marketplace administration must remain separate from club roles.** `kp_creator_members` is the sole creator authorization mapping. Existing club roles and `private.platform_admins` must not implicitly grant marketplace finance, operations or moderator roles.
6. **Legacy import is a separate controlled migration.** Map club merchandise into the founding creator only after product, inventory, order, payment and fulfilment reconciliation. Historical payments must not create new creator earnings or replay webhooks. Donations are excluded. Keep old shop objects intact through the rollback window.
7. **No production write tests.** Main-project checks remain read-only until an exact migration and deployment package are approved. No fixtures, demo creators, test transactions or live checkout tests are to be inserted into production.

## Creator share-link API contract

The Edge Function already contains a `share_create` action with these safeguards:
- Requires a verified Supabase Auth bearer token.
- Accepts a product UUID, not a browser-supplied creator UUID.
- Requires the product to exist and be published.
- Derives the creator from the product row.
- Requires an active `kp_creator_members` row for the authenticated user and derived creator.
- Requires the creator to be active.
- Generates 32 cryptographically random bytes (256-bit token); stores only SHA-256 hash.
- Returns the raw token once, together with the share-link ID and canonical creator/product slugs.

The public `share_resolve` action validates the token hash and active/expiry state, then rechecks that both product and creator remain published/active. It does not record engagement by itself.

### DTO correction made on the feature branch

The public marketplace frontend reads `resolved.creator.display_name`, while the Edge Function previously returned only `creator.name`. The Edge Function response now returns both `display_name` and the backwards-compatible `name` alias. This is a response-contract correction only; it does not create a link or record engagement.

## Creator UI integration still required

The current `creator/dashboard.html` is explicitly a design preview. `creator/dashboard.js` only switches between static panels. It has no Supabase browser client, no live Auth session, no product query and no share-link controls.

To complete creator-side link creation safely:
1. Add a share action to each creator-owned published product in Products & Inventory.
2. Obtain the current authenticated session from the one shared Supabase browser client. Never accept a user ID, creator ID or membership claim from form fields.
3. Call `POST /functions/v1/kp-marketplace` with `action: "share_create"`, the session bearer token and the selected product UUID.
4. Construct the customer URL using the returned opaque token as `?ref=<token>`; do not expose the token hash or service-role key.
5. Provide copy and native-share actions, show a clear success/failure state, and never create a token for drafts, unpublished products, suspended creators or products outside the active user's creator membership.
6. Do not record `share_opened`, `product_viewed` or `add_to_cart` events until a privacy/consent policy is decided and implemented. Link resolution is permitted without analytics.
7. Add browser tests for no session, expired session, inactive membership, another creator's product UUID, unpublished product, successful create, copy fallback, native share cancellation, revoked link and expired link.

**Integration dependency:** no browser Auth client/bootstrap is currently wired into the static creator dashboard. The UI must not invent a localStorage token parser or silently assume an authenticated user. The shared client and public publishable/anon configuration must be introduced as a deliberate Auth integration before the dashboard can invoke this endpoint.

## Catalogue and social-preview blockers

- The current catalogue Edge Function fetches up to 500 active creators and 500 published products, then filters, sorts and paginates in memory. This is a known scale and correctness limitation; replace it with database-side filtering/ranking and stable cursor/offset pagination before a larger launch.
- Verify every referenced view/table/column against the final migration, including `kp_product_rating_summary`, `kp_product_discovery_metrics`, `kp_product_media`, inventory columns and category fields.
- GitHub Pages needs generated, crawlable product-specific HTML pages with escaped title/description and unique Open Graph/Twitter metadata. Product pages must include only currently published products belonging to active creators; stale pages for unpublished/suspended items must be removed.
- Approved media needs a stable, publicly fetchable social preview derivative. Current private Storage signed URLs expire and are not suitable as durable social-card URLs. Do not rely on Supabase Storage image transformations that require a paid plan.

## Release status

- Main Supabase project: read-only inspected.
- Marketplace schema: not present in production; SQL drafts remain unapproved.
- Creator share backend: implemented in branch; response DTO alignment corrected.
- Creator share UI: not implemented; dashboard remains a static preview pending shared Auth client integration.
- Public engagement analytics: must remain disabled pending consent decision.
- Crawlable product pages: not implemented.
- Production migrations/functions/payments/Pages: not deployed.
- PR #1: keep open, draft and unmerged until the remaining gates are reviewed and explicitly approved.
