# KREATIVE POD — Marketplace Experience and Product Sharing Contract

**Brand:** Union for Creators  
**Platform:** KREATIVE POD  
**Founding partner:** Timau Union FC  
**Frontend:** GitHub Pages, vanilla HTML/CSS/JavaScript  
**Backend:** Supabase; KES; Africa/Nairobi

## 1. Experience principles

- KREATIVE POD is one shared creator marketplace, not a collection of independent creator shops.
- The homepage should lead with creator discovery and shopping, not a static brand manifesto.
- The brand promise is **Union for Creators**: independent creator identity with shared discovery, customer journey, cart and checkout.
- Timau Union FC is the founding creator and launch partner. It is not a second shop.
- The Timau Union FC support/donation section appears at the bottom of the KREATIVE POD homepage, visually distinct from merchandise commerce. The support details expand only after a customer selects the support action. Donations are never marketplace product orders, sales, creator earnings or payout balances.
- Existing club-shop records and functionality must be preserved and reconciled during migration; no old records are silently discarded or rewritten.

## 2. Creator-attributed product sharing

Every published product must have a stable share URL that can be copied or shared through native mobile share sheets and common social platforms.

A shared product link carries both the creator slug and product slug. On arrival:
1. Resolve the creator and verify that the product belongs to that creator and is currently published.
2. Show a creator introduction/context strip near the top of the marketplace.
3. Show the selected creator's published products first, with the shared product prominently identified.
4. Continue with the wider marketplace catalogue below, sorted by the selected discovery mode.
5. Keep the shared cart, customer account and checkout global to KREATIVE POD. The creator link is attribution and discovery context, not a separate store or checkout.
6. If the creator/product is unavailable, show a safe unavailable state and continue to the wider marketplace. Never expose draft, suspended, rejected or archived products.

Product sharing should support Web Share where available, a copy-link fallback, and share-ready Open Graph/Twitter metadata with product title, creator name, product image and canonical URL.

**GitHub Pages crawler limitation:** social preview bots generally do not execute client-side JavaScript. Query-string pages that set metadata after page load will not reliably produce product-specific link previews. Before public launch, create crawlable product share pages with server/build-generated metadata (or another verified server-rendered metadata route) while retaining the same canonical marketplace product experience. Do not claim social preview support until tested in WhatsApp, Facebook and other target crawlers.

## 3. Discovery

The catalogue supports combined search, sorting and filters.

Sort modes:
- Recommended (confidence-adjusted ratings + verified sales velocity + freshness + availability)
- Popular
- Top rated
- Best sellers
- Most reviewed
- New arrivals
- Price low-to-high
- Price high-to-low

Filters:
- Category and subcategory
- Creator
- KES price range
- Minimum rating
- Stock availability
- Made-to-order
- Condition
- Date added
- Delivery/collection availability only when actual location coverage exists

Search covers product title, description, category and creator. Filters combine, are shareable in the URL, show active filter chips and provide clear-all and useful empty states. Paid placement must be labelled and never disguised as organic ranking.

## 4. Product card and creator identity

Product cards must show actual approved product media, title, KES price, creator attribution, stock/made-to-order state and verified rating/review count when available. Never fabricate product cards, ratings, sales counts, stock or creator testimonials. Share action is available on every product card.

Creator profiles are identity/about pages, not independent checkout stores. They show creator story and approved products, with a path back to all marketplace discovery.

## 5. Customer journey

- One shared cart and one checkout for products from multiple creators.
- One customer parent order, split into creator-specific fulfilment suborders.
- Unified customer tracking, with creator-specific fulfilment milestones shown accurately.
- Existing Timau Union FC merchandise catalogue, customer/order history, payment history, inventory movements and fulfilment records must be retained and reconciled. Club donations remain separate.
- The marketplace must not replace or disrupt the existing club-shop checkout until migration, reconciliation and controlled live payment checks are approved.

## 6. Homepage content order

1. KREATIVE POD navigation and clear marketplace entry.
2. Hero: Union for Creators.
3. Marketplace discovery/search/sort/filter.
4. Creator rail and product catalogue.
5. How the union works.
6. Creator invitation/workspace entry.
7. Timau Union FC support/donation section at the bottom of main content, with details revealed only on click.
8. Footer and legal/contact links.

## 7. Current implementation status

The current feature branch contains a responsive homepage, connected catalogue request, search, all eight sort choices, combined category/creator/rating/availability/condition/price filters, URL-persisted filter state, active filter chips, creator rail, product cards and creator-first product landing layout. Incoming opaque `ref` links are validated with the server-side `share_resolve` action before the catalogue is requested. The exact shared product is featured first, the creator's other published products follow, and union-wide discovery remains below.

The homepage config points to the public function URL for Supabase project `owvvimydkjsjlrmnzvdi`. This is a public endpoint address, not a secret. It will return a temporary unavailable state until the separate marketplace Edge Function and reviewed SQL are deployed and validated. The catalogue remains free of demo records; only active creators and published products are returned.

The public product-card share action currently generates a canonical creator/product URL. Opaque creator referral tokens can be resolved when supplied, but the creator workspace does not yet mint/share those tokens in its UI, and public engagement events are not emitted from the homepage pending an explicit privacy/consent decision. GitHub Pages crawler-specific static social preview generation is also still outstanding.

Before enabling the live catalogue:
- Add a privacy-safe public catalogue projection/API.
- Confirm product media storage and moderation.
- Implement creator-first ordering and safe creator/product ownership validation.
- Implement ranking and all filter semantics server-side or in a verified query layer.
- Implement crawlable product share metadata/pages.
- Add real cart/checkout, customer order tracking and authenticated creator operations.
- Validate mobile, accessibility, performance, SEO and social previews.

This document is a design/implementation contract, not authorization to change production.
