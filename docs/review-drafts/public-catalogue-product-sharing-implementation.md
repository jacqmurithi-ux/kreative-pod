# KREATIVE POD — Public Catalogue, Creator Attribution & Product Sharing

**Status:** implementation contract / review draft. Not production-ready and not executable SQL.
**Branch:** `feat/creator-workspace-supabase-foundation`
**Scope:** public marketplace discovery, creator-first product landing, social sharing, verified product ratings and crawlable product previews.

## Product experience

### Creator-attributed landing

A share URL identifies both the creator and product, for example:

`https://timauunionfc.co.ke/kreative-pod/product.html?creator=<creator-slug>&product=<product-slug>&ref=<share-token>`

The first screen must resolve the exact product and creator identity. The page presents:
- creator name, approved profile image, short bio and creator profile link;
- the shared product's image gallery, title, price in KES, availability and verified rating;
- a clear add-to-cart action (connected to the single shared marketplace cart);
- a creator collection section showing that creator's other published products;
- a visually separate "Discover more from the union" section with other creators' products.

The shared product is pinned first. The remainder of that creator's catalogue is shown before union-wide discovery. A product must never be attributed to a different creator based on an untrusted query parameter: resolve the product by its canonical slug and verify that its creator slug matches the requested creator slug. Invalid, unpublished, suspended-creator or mismatched links return a safe not-found response.

### Product sharing and lead attribution

Every product card and product detail page offers native share on supported devices and a copy-link fallback. The canonical share URL contains a random, opaque share token, not a user ID, email, or private creator membership identifier.

The server records share-link creation and attributable visits using a one-way token hash. Do not treat an ordinary page view as a sale. Attribution is carried into the cart/order as a referral snapshot and is credited only when the order payment is verified. Attribution reporting distinguishes:
- share link created;
- share landing opened;
- product viewed;
- add-to-cart;
- checkout started;
- payment verified.

Use a configurable attribution window and a deterministic last eligible creator-share touch unless a later business policy chooses another model. The referrer creator must be one of the creators represented by the referred product. Do not let a creator earn commission on another creator's order lines. For a mixed-creator parent order, attribute each suborder only to its own creator; creator referral analytics may record the referring creator separately, but it must not alter the commission ledger unless an explicit referral-fee policy is approved.

Apply rate limits, bot filtering and deduplication to analytics. Public events must not expose customer identity. Do not store raw IP addresses; if abuse prevention requires network signals, use short-lived keyed hashes with retention limits and document the purpose.

## Catalogue discovery

### Sort options

- Recommended (default): confidence-adjusted verified rating + relevance + recent verified sales velocity + freshness + stock availability.
- Popular: deduplicated qualified product views and share-to-view engagement over a defined rolling window; filter obvious bots.
- Top rated: confidence-adjusted rating, with minimum evidence/quality rules.
- Best sellers: verified paid units, net of refunded/returned units, over selectable time windows.
- Most reviewed: visible verified reviews only.
- New arrivals: publication timestamp, not draft creation timestamp.
- Price: low to high / high to low.

Paid placement, if introduced, must be explicitly labelled and must not masquerade as organic ranking.

### Filters and search

Combine search with category, creator, minimum rating, KES price range, in-stock / made-to-order, condition, date published and supported fulfilment options. Keep filter state in shareable URL parameters, show active filter chips and provide a one-click clear-all action. Search title, description, category and creator display name. Exclude unpublished products and products belonging to suspended or closed creators from public results.

### Rating integrity

A review can be submitted only for a specific order line after verified payment and confirmed delivery or collection, and after refund/dispute/reconciliation checks clear. Production completion is the creator cashout gate; it is not the customer review gate. Enforce one review per order line, prevent creator self-ratings, and allow a separate review for a separate later purchase. Public review projections expose only approved display name (or anonymous label), rating, review text and date; never Auth UUID, email, order ID or internal moderation notes.

Use a confidence-adjusted ranking score (Bayesian or Wilson-style lower confidence bound) rather than raw average rating. A single five-star review must not outrank products with a substantial, consistently positive review history. The rating average and count must be derived from visible verified reviews, not creator-entered fields.

## Media and image handling

The current foundation draft has no product media table or Storage policy. Before public catalogue implementation:
1. Add a product media relation with product ID, storage object path, alt text, sort order, moderation state, dimensions and timestamps.
2. Keep bucket private to uploads; expose only approved product media through a reviewed public read path or public bucket with strict upload restrictions and no private customer documents.
3. Validate MIME type, file size, dimensions and image decoding; generate safe derivatives and strip EXIF metadata.
4. Creator uploads must be scoped to their own product namespace. A creator cannot overwrite another creator's object by changing a path.
5. Product publication must require at least one approved primary image, unless an explicitly approved no-image product type is supported.

## Crawlable social previews on GitHub Pages

GitHub Pages serves static HTML; social crawlers commonly do not execute the catalogue JavaScript. A query-string product URL that changes `document.title` after JavaScript runs is therefore insufficient for reliable Open Graph previews.

Before enabling social sharing, implement a static product-page generation step in GitHub Actions:
- fetch only approved public catalogue data from a dedicated read-only server endpoint during the build;
- generate one crawlable HTML page per published product with canonical URL, title, description, absolute primary image URL, Open Graph and Twitter Card metadata;
- escape all creator/product content and validate image URLs;
- do not put credentials or service-role keys in workflow logs or artifacts;
- do not publish customer, order, payout or unpublished product data;
- remove or replace generated pages when a product is unpublished or its creator is suspended;
- ensure generated product pages fall back to the common product shell for interactive cart and discovery.

A static build can become stale between catalogue updates. Define a safe regeneration trigger and a scheduled refresh. Do not promise instant previews until regeneration and deployment complete. If the current GitHub Pages workflow cannot securely access a public projection without exposing privileged keys, use a public read-only endpoint with narrowly scoped access or a reviewed server-side page-generation service; never embed a service-role key in Actions or browser code.

## API contracts

### Public catalogue endpoint

Input:
- `action: "catalogue"`
- optional `creator_slug`, `product_slug`, `search`, `sort`, `category`, `creator`, `min_rating`, `min_price_kes`, `max_price_kes`, `availability`, `condition`, `published_after`, `limit`, `offset`.

Output:
- `products[]`: only public-safe fields (id/slug/title/description/price/currency/primary image/creator display name and slug/category/rating count and average/verified units sold/availability/published timestamp);
- `entry_creator`: safe public profile fields for the creator in the share URL;
- `focused_product`: safe public product projection for the requested product;
- `creators[]`, `categories[]`, `total`, `has_more`, and active sort/filter metadata.

The endpoint must enforce bounded pagination, validated sort allow-list, validated filter values, rate limits and safe error messages. Never return raw `kp_product_reviews`, `kp_orders`, `kp_payments`, `kp_creator_members`, `kp_creator_ledger` or customer identity fields.

### Share attribution

A share-link creation endpoint returns an opaque random token and canonical URL. A landing event records only the token hash, product, creator, coarse event type and timestamp. Checkout attaches eligible referral metadata to the relevant creator suborder; payment finalization freezes the attribution snapshot. Duplicate events and webhook retries must be idempotent.

### Public review projection

Expose an approved review DTO only. Keep the raw review table inaccessible to public clients. Moderation and submission remain trusted server operations.

## Required database additions to reconcile before writing executable migration

The reviewed base schema currently contains `kp_products`, `kp_creators`, `kp_categories`, `kp_inventory`, `kp_product_reviews`, `kp_creator_orders`, `kp_order_items` and `kp_payments`. It does **not** currently define product media, public creator profile image fields, product publication timestamp, product view/share analytics, referral token records, or a public-safe review projection. The current product table uses `slug` scoped to creator and has no global product slug.

A follow-on schema review must decide and implement:
- `kp_product_media` and Storage bucket/object policies;
- public creator profile fields and publication/moderation controls;
- product publication timestamp and canonical URL strategy;
- `kp_share_links` and append-only `kp_product_engagement_events`;
- verified-sales and review aggregates with refund/return adjustments;
- a public-safe catalogue projection with an explicit grant/RLS boundary;
- referral snapshots on creator suborders/order items, without cross-creator commission leakage;
- static page generation data contract and removal of stale/unpublished product pages.

Do not add denormalized creator-entered rating or sales counters. Any cached aggregates must be maintained transactionally or by a replayable aggregation job and reconciled against source events.

## Acceptance tests

1. A creator share link resolves the correct creator and product, with the product pinned first.
2. The creator's other published products appear before union-wide recommendations.
3. A mismatched creator/product slug, unpublished product or suspended creator returns not found and reveals no private data.
4. Share tokens are unguessable, stored hashed, scoped to the creator/product, expire or revoke according to policy, and cannot be used to impersonate a customer.
5. A share click never creates a sale or ledger entry.
6. A verified payment records attribution once; duplicate webhooks do not duplicate conversion counts.
7. Mixed-creator orders keep creator sales and commission isolated by creator suborder.
8. Popular ranking excludes bot traffic and deduplicates repeated events.
9. Best sellers exclude unpaid and fully refunded/returned units.
10. Top-rated ranking is confidence-adjusted and resists a one-review spike.
11. Reviews require a paid order line and confirmed delivery/collection; creators cannot review their own products.
12. Public DTOs contain no Auth UUID, customer email, order IDs, raw review row IDs or internal moderation fields.
13. Product image upload cannot cross creator boundaries; unapproved media never appears publicly.
14. Generated social HTML contains correct canonical, Open Graph and Twitter metadata and is safe against HTML injection.
15. When a product is unpublished or a creator is suspended, generated pages are removed/replaced on the next successful build.
16. Search, sorting and filters combine correctly, preserve URL state and paginate without duplicate/missing rows.

## Release boundary

This document is an implementation contract only. It does not authorize production schema changes, storage bucket changes, public endpoint deployment, GitHub Pages deployment, Paystack configuration, legacy shop cutover or production data import. Those require separate review and explicit approval.
