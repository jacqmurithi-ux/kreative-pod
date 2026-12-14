# KREATIVE POD

**Create. Connect. Sell. Grow.**

KREATIVE POD is a creator-commerce and lifestyle marketplace being piloted through Timau Union FC in Timau, Kenya.

## Pilot principles

- KREATIVE POD is the long-term independent platform brand.
- Timau Union FC is the founding launch partner for the pilot.
- The pilot is built as a static website on GitHub Pages with Supabase as the persistent backend.
- The platform must be portable to `kreativepod.co.ke` when the business is ready to operate independently.
- The existing Timau Union FC website, shop, authentication and production data must remain undisturbed.

## Technology

- Frontend: HTML, CSS and vanilla JavaScript (no Vercel dependency).
- Hosting: GitHub Pages.
- Backend: Supabase (Postgres, Auth, Storage and Edge Functions where required).
- Currency: KES.
- Business timezone: Africa/Nairobi.

## Development safeguards

1. Never commit Supabase service-role keys, payment secrets or other credentials.
2. Use a separate, clearly namespaced set of marketplace tables and policies in Supabase.
3. Review schema, RLS policies and migration SQL before applying production changes.
4. Do not modify Timau Union FC shop tables, payment flows or existing authentication without an explicit migration plan and approval.
5. Keep payment, order, commission and inventory records auditable.

## Initial build sequence

1. Establish the KREATIVE POD visual identity and responsive public shell.
2. Define the pilot marketplace roles and user journeys.
3. Design and review the isolated Supabase schema and RLS policies.
4. Implement creator profiles, storefronts and product listings.
5. Add cart, checkout, order management and fulfilment workflows.
6. Test the pilot before connecting a public Timau Union FC subdomain.

## Local preview

Open `index.html` in a browser. No build step is required.
