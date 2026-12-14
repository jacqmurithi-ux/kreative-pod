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

GitHub Actions run **49349504131** (latest catalogue endpoint commit; Deno type-check passed; existing PostgreSQL kernel suite passed) completed the Deno type-check, applied the review SQL in disposable PostgreSQL, and passed the checkout, payment, inventory, expiry, event immutability, creator product isolation, raw-payment privacy and production-completion cashout tests. The production-completion test verifies that an active dispute hold blocks release, a cleared hold allows paid earnings to become available, and duplicate completion requests do not create duplicate releases.

This is a PostgreSQL 16 compatibility harness with minimal Supabase-like roles and an Auth table. It is not a complete Supabase platform emulator and does not validate Paystack credentials or external webhook delivery.

## Implemented in this stage — production completion eligibility

- `supabase/review/20261214_kp_production_completion_eligibility.review.sql` adds an audited `production_completed` event and a service-role-only operation. The `kp-marketplace` Edge Function verifies the caller's Supabase JWT before forwarding the actor ID to this RPC.
- Creator earnings become available for payout after verified payment AND explicit production completion (`creator_order.status = 'ready'`). Delivery/collection is not required for cashout.
- Paid but production-incomplete earnings remain pending; unpaid orders cannot become available.
- Latest refund/dispute and reconciliation holds block release. A repeated production-completion request is idempotent.
- Delivery/collection remains separate for customer tracking and verified-purchase reviews.

## Public catalogue endpoint — first implementation pass

- The `catalogue` action has been added to `supabase/functions/kp-marketplace/index.ts`.
- It reads only active creators and published products, then explicitly allow-lists public response fields. It does not return customer, order, payment, creator-membership or ledger records.
- A creator/product share request verifies that the product belongs to the named active creator. Invalid, unpublished or mismatched creator/product links return not found.
- The shared product is pinned first, followed by that creator's products and then other active creators' published products.
- Implemented filters include text search, category, creator, minimum verified rating, stock availability, made-to-order availability and bounded pagination. Implemented ranking includes Bayesian-style recommended/top-rated, newest, most-reviewed and price ordering.
- Popular and best-seller sorts deliberately return an unavailable response until qualified engagement and verified net-sales aggregates exist. The endpoint does not invent those metrics.
- The Edge Function Deno type-check passed in GitHub Actions run 49349504131.

### Public catalogue still incomplete

- Product media schema and first-pass upload validation are now drafted. The catalogue returns short-lived signed URLs for approved images. A complete sanitized derivative pipeline and permanent social-preview image delivery are still missing.
- Share-token creation, hashed share-link storage, visit/conversion events and order attribution are not implemented. Current homepage share buttons still generate creator/product query links, but attribution is not yet recorded.
- Verified review submission and privacy-safe public review projection are now drafted in `supabase/review/20261214_kp_verified_reviews.review.sql`; see the verified-review section below. Runtime testing is limited to the disposable PostgreSQL harness.
- The homepage does not yet have a configured deployed API URL; no function has been deployed and no production catalogue is live.
- Crawlable per-product Open Graph/Twitter HTML generation and stale-page removal are not implemented.
- The catalogue action currently retrieves a bounded working set for server-side filtering; it needs indexed database-side filtering/ranking and explicit abuse/rate controls before production.

## Product media and secure upload — first implementation pass

- `supabase/review/20261214_kp_product_media_storage.review.sql` adds creator-scoped product media metadata, moderation state, MIME/size constraints and a private `kp-product-media` bucket. It is review-only and depends on the marketplace foundation.
- The `media_upload_url` action verifies the Supabase user, active creator membership and product ownership before issuing a signed upload URL. Paths are server-generated and scoped to creator/product/media UUID.
- The `media_finalize` action downloads the uploaded object server-side, enforces the 8 MB limit, checks JPEG/PNG/WebP file signatures (not just client MIME), and registers it as `pending` moderation. SVG and other formats are rejected.
- Pending uploads are not returned by public catalogue reads. Creators receive a short-lived signed preview URL. Approved media are returned by the catalogue using one-hour signed URLs.
- The private bucket is not public. No browser Storage object policies are added; uploads and signed URL creation are brokered by the trusted Edge Function.
- GitHub Actions run **49350401102** passed after applying the media SQL against a minimal Storage catalog fixture and type-checking the Edge Function. This validates the migration DDL shape, not the Supabase Storage API or object-policy runtime.

### Product media limitations / release blockers

- Image dimensions, decompression-bomb limits, EXIF stripping, resizing/derivative generation and malware scanning are not implemented. Magic-byte and size checks are not a complete image-sanitization pipeline.
- Media moderation/approval administration is not implemented. Uploaded images remain pending and therefore do not appear in public catalogue results until a trusted review operation exists.
- Product page social-preview assets need a stable public image delivery strategy; one-hour signed URLs are not suitable as permanent Open Graph image URLs.
- Supabase documents Storage image transformations as Pro-plan-and-above. Because this project must remain on Free, the implementation must not depend on that feature or incur transformation charges. A pinned WebAssembly image-processing pipeline (or another zero-cost controlled derivative build) must be validated before approval. Supabase's Edge Function image-manipulation guidance warns that large image processing can exceed function CPU/memory limits.
- The upload path and signed-upload behaviour require integration testing against an actual isolated Supabase Storage project before production.

## Share attribution schema — first implementation pass

- `supabase/review/20261214_kp_share_attribution.review.sql` adds opaque-link storage using SHA-256 token hashes; the raw share token is not persisted.
- Share links are tied by composite foreign keys to the exact product and creator. Event rows are similarly constrained so an event cannot be assigned to another creator's product.
- The event model supports share opens, product views, add-to-cart, checkout-started and attributed-purchase events, with deduplication keys and a unique purchase attribution per order/share link.
- Order items can retain a share-link reference and token hash. This is the intended attribution boundary: creator credit is attached only to the matching purchased line, never to other creators' lines in a mixed basket.
- GitHub Actions run **49351017474** passed after applying this schema in the disposable PostgreSQL harness.

### Share attribution still incomplete

- The Edge Function now has first-pass `share_create`, `share_resolve` and `share_event` actions. Share tokens are random 256-bit values; only SHA-256 hashes are stored. Creation verifies the signed-in user, active creator membership, published product and active creator. Resolution checks token status/expiry and revalidates product/creator publication state.
- Public engagement accepts only `share_opened`, `product_viewed` and `add_to_cart`; event and visitor IDs are validated as UUIDs, visitor IDs are stored only as SHA-256 hashes, and client event submissions cannot claim checkout or purchase conversions.
- Isolated PostgreSQL schema test run **49351017474** passed. Edge Function type-check and the full existing database suite passed in run **49351296963**.
- No homepage or creator dashboard sharing UI is connected to these actions. Do not describe attribution as live.
- Checkout now accepts an optional opaque share token per cart line, includes it in the idempotency request hash, and calls a service-role-only SQL routine to bind a still-valid token only to the matching product/creator order line. Invalid, expired or revoked tokens are ignored rather than blocking a legitimate checkout.
- A verified payment-state event creates an idempotent `purchase_attributed` event only for order lines with a bound share link. The event is created inside the payment-state transaction; a repeated provider event cannot create another attributed purchase.
- Checkout-bound attribution SQL and the full Edge Function type-check/database harness passed in GitHub Actions run **49352453368**.
- Runtime integration tests with realistic creator/product/order fixtures, token replay, revocation races, mixed-creator baskets and webhook retries remain required. Creator-visible attribution analytics and UI are not connected.
- Conversion windows, visitor pseudonymization, bot filtering, consent/privacy wording and creator-visible analytics still need explicit design and tests.

## Verified reviews and privacy-safe public projection — first implementation pass

- `supabase/review/20261214_kp_verified_reviews.review.sql` adds a server-only review submission routine and a service-role-only PostgREST wrapper.
- Eligibility is checked against the exact order line: the authenticated customer must own the parent order; the order must be marked paid/verified and have a matching immutable `kp_payment_state_events.state='verified'` record; the creator suborder must be `delivered` or `collected`; and a matching immutable delivery/collection confirmation must exist with both clearance flags true.
- The latest refund/dispute and reconciliation clearance events are checked. An active hold blocks submission until a later clear event is recorded.
- Active or suspended creator membership blocks a creator-team member from reviewing their own creator's product.
- The existing unique constraint on `kp_product_reviews.order_item_id` enforces one review per purchased line. A later purchase has a new order line and may be reviewed separately.
- New reviews enter `pending` moderation. Only active marketplace moderators, operations admins or superadmins can approve, hide or flag reviews. A normal buyer or creator cannot moderate.
- Review content and purchase identity are immutable after submission; moderation metadata is the only permitted update. Deletion is blocked.
- `kp_product_reviews_public` exposes only product ID, rating, review title/body, a generic “Verified buyer” label and date. It excludes Auth IDs, email, order IDs, order-item IDs and moderation identity.
- `kp_product_rating_summary` exposes only counts and averages from visible verified reviews. Both public views are explicitly granted read access; the underlying review table remains inaccessible to anonymous/authenticated clients.
- Edge Function actions: `review_submit` verifies the caller's Supabase JWT before invoking the guarded RPC; `review_moderate` is similarly authenticated and authorized in SQL; `review_list` returns only the allow-listed public projection with bounded pagination.
- The isolated PostgreSQL suite tests successful verified review submission, pending moderation, active-hold blocking and clearance, duplicate-line rejection, non-customer rejection, creator self-review rejection, non-moderator moderation rejection, moderator approval, public-field privacy and aggregate counting.

### Verified-review limitations still to close

- The tests use a disposable PostgreSQL harness with controlled fixtures; they do not yet validate a full Supabase Auth/PostgREST deployment or a live browser customer journey.
- No customer account UI, “Write a review” entry point, creator review dashboard, reporting/appeals queue or moderator console is connected.
- Review text is tag-stripped and length-limited server-side; the eventual UI must still render it as text (never inject it as HTML), add abuse/reporting controls and publish a clear review/content policy.
- Confirmation records are trusted operational records. Delivery/courier/customer confirmation workflows and evidence verification need to be completed and integrated before reviews can be used in production.
- Review submission and moderation have not been deployed. No production schema, data or website has changed.

## Popularity and verified best-seller metrics — first implementation pass

- Added `supabase/review/20261214_kp_product_discovery_metrics.review.sql`, a read-only public aggregate view over the append-only share-engagement and payment-state event streams.
- Engagement signals: unique hashed visitors for `share_opened` / `product_viewed` and `add_to_cart`, with 7-day and 30-day windows. A visitor is counted once per product/window/event class; raw event rows and visitor hashes are never exposed by the public view.
- Popularity score (30-day) is an explicit weighted score: engaged visitors + 4× cart visitors + 8× verified net orders. It is a ranking signal, not a promise of organic reach or proof against coordinated/bot traffic.
- Best sellers are based on order-line quantities linked to Paystack payment-state events whose latest state remains `verified`. Orders whose latest payment state is `refunded` or `disputed` are excluded. The payment-event guard now permits those later transitions only when the request carries Supabase's verified `service_role` JWT claim; ordinary client sessions cannot append them. Payment-state and clearance-event timestamps use `clock_timestamp()` so ordering remains deterministic even when a batch records multiple changes in one transaction. Failed, pending and unverified orders do not count. Metrics include 7-day, 30-day and all-time verified net units, plus 30-day net orders.
- Catalogue now reads the metrics view and enables `popular` and `best_sellers` sorts. Best sellers sort by 30-day net units, then net orders and all-time units; popularity sorts by the recorded 30-day score, then verified sales tie-breakers.
- Existing ranking options remain available. The metrics are returned as aggregate DTO fields only; no order/customer/payment identifiers are returned.
- The isolated database workflow applies this view after the operations, share-attribution and verified-review SQL. New tests exercise deduplicated visitor counts, inclusion of verified paid units, and removal of only the refunded order's units after an authorized refund transition. Latest successful database kernel run: [49357547906](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49357547906).

### Popularity and sales metric limitations

- Current engagement event capture is tied to creator product share links. It does not yet represent all organic catalogue impressions or on-site search exposure.
- Visitor hashes are pseudonymous, not proof of a unique human. Public event rate limiting, bot scoring and abuse monitoring are still required before using popularity for paid placement or creator compensation.
- Refund/dispute exclusion is currently at payment/order state level. Partial refunds and item-level returns require explicit line-level adjustment events before they can be reflected precisely.
- No engagement or sales counts have been fabricated or seeded. Products without qualifying events naturally show zero.
- The new SQL is review-only and is applied only in the disposable PostgreSQL CI harness. Production Supabase and the public website remain unchanged.

## Implementation constraints discovered

- The project must remain on Supabase Free. Supabase's current Storage image-transformation documentation states that image resizing is available on Pro and above; do not rely on it for this project.
- Supabase documents WebAssembly-based image manipulation for Edge Functions, while warning about memory/CPU limits for large images. Any derivative pipeline must be pinned, size-limited and tested within Free-tier constraints before adoption.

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
