# Marketplace discovery and isolation test plan

Status: review companion to `first-kp-marketplace-foundation.sql`. No live schema or data changed.

## Customer ratings and review eligibility
- A customer may review a product only against an order line they purchased after that creator sub-order reaches confirmed delivery or collection.
- Require a verified payment and clear refund/dispute/reconciliation checks before enabling review submission.
- One review per order line; a customer who legitimately buys the same product again may review that later purchase separately. Display review count and average, not just a star score.
- Do not allow creators to rate their own products or edit/delete customer reviews. Customer edits can be allowed for a short policy-defined window, with moderation and audit history.
- Add report-review, moderation states, spam/rate limits and audit trail before public launch.
- Review identity is private by default; public display can use a customer-chosen display name, never expose email or Auth UUID.

## Ranking and recommendations
Use separate, explicit sort modes rather than one opaque score:
1. Recommended: relevance to current category/search and filters, then a confidence-adjusted rating signal, verified sales velocity, freshness and in-stock status.
2. Top rated: confidence-adjusted rating with a minimum-review confidence treatment; show review count so a 5.0 from one review is not treated as equivalent to 4.8 from 500.
3. Best sellers: verified paid units over a selectable period, excluding cancelled/refunded/disputed transactions.
4. New arrivals: published date descending.
5. Price: low-to-high and high-to-low.
6. Most reviewed: verified visible review count.
7. Creator picks / featured: editorially curated and labelled as sponsored/featured where applicable.

For recommendations, use a Bayesian/Wilson-style confidence adjustment rather than raw average stars. Do not let ratings alone determine ranking. Filter out unpublished, suspended-creator, unavailable and out-of-stock items by default; optionally offer an explicit “include out of stock” filter. Use deduplicated, server-derived sales events. Do not allow paid placement to masquerade as organic ranking.

## Common customer filters
- Category and subcategory
- Price range (KES)
- Minimum rating (e.g. 4★ & up)
- Creator / creator profile
- Availability: in stock, made to order, include out of stock
- Product condition: new / used
- Delivery or collection availability / location, once shipping coverage is modelled
- Date added / new arrivals
- Sort: recommended, top rated, best sellers, most reviewed, newest, price low-high, price high-low

Search should support title, description, category and creator name. Filters must combine server-side, be URL-shareable, show active-filter chips, offer clear-all, and return a useful empty state. Facets/counts must respect public visibility and not leak draft products or private creator/order data.

## Required automated RLS tests
Run against an isolated local/test Supabase database, never production. Use pgTAP (or an equivalent isolated integration harness) and real JWT subject claims.

Fixtures created by a privileged test setup:
- Creator A + Auth user A + one product A + one creator order A + ledger A
- Creator B + Auth user B + one product B + one creator order B + ledger B
- A customer account with one verified order line and one delivered/collected confirmation
- A separate operations/admin account provisioned through the trusted test fixture

Assertions for Creator A:
- Can SELECT own creator profile, products, inventory, creator orders, order lines, fulfilment events and ledger.
- Cannot SELECT Creator B's profile, products, inventory, order lines, fulfilment events, ledger or payout items.
- Cannot UPDATE Creator B product/inventory/order state by supplying B's UUID.
- Cannot reassign an owned product to Creator B by changing creator_id.
- Cannot INSERT/UPDATE/DELETE payment rows, webhook events, commission rules, ledger entries, payout batches/items/transfers, admin memberships or delivery confirmations.
- Cannot rate a product without an owned order line that has confirmed delivery/collection and passed refund/dispute/reconciliation checks.
- Cannot rate another customer's order line or submit a second review for the same order line.
- Anonymous user cannot read creator-private tables or unpublished catalogue records.
- Customer can see only their own customer-safe order projection and cannot access creator ledgers or other customers' orders.
- Operations role has only the explicitly granted marketplace-wide privileges and every privileged write is audited.

Also test Creator B symmetrically, revoked/suspended memberships, multiple explicitly granted creator memberships, anonymous access, stale/deleted Auth identities, and cross-creator composite-FK attempts.

## Release gate
The SQL draft is intentionally incomplete: its own review-gap comments identify server-only transactional procedures, immutable event enforcement, customer order projection, admin provisioning and storage policies still required. Do not apply it until those are implemented, tested and reviewed. Generate the actual timestamped migration with the Supabase CLI in the repository after checking the local CLI version and migration history.
