# KREATIVE POD foundation validation status

Status: static review only. No database migration or pgTAP test has been executed.
Target production project: `owvvimydkjsjlrmnzvdi` (read-only reconnaissance only).
Branch: `feat/creator-workspace-supabase-foundation`.

## Draft files and intended reading order

1. `first-kp-marketplace-foundation.sql` — initial table and RLS structure. Incomplete; do not execute alone.
2. `first-kp-marketplace-hardening-addendum.sql` — privilege narrowing, direct-write removal, creator ownership immutability and append-only guards. Review draft only.
3. `creator-isolation-expanded.pgtap.sql` — expanded creator isolation and direct-write-boundary test template. Requires isolated fixture setup.
4. `creator-discovery-and-rls-test-plan.md` — review eligibility, ranking, filters and release test matrix.
5. `production-schema-reconnaissance-and-foundation-alignment.md` — observed production schema facts and safety boundaries.

The SQL files are not yet a timestamped Supabase migration. They are not approved for production use. The base and addendum need a complete end-to-end review as one migration sequence, including grants, RLS, helper ownership, trigger ownership, policy behavior, and function exposure.

## Static review changes made

- Removed the unsafe direct client review INSERT policy from the base draft. Review submission is now explicitly reserved for a guarded server-side operation.
- Added a hardening addendum that scopes privilege changes strictly to named `kp_*` relations. It contains no schema-wide privilege changes and does not alter existing club-shop tables or private shop helpers.
- Restricted creator product DML to draft/rejected listing fields; creator ownership and publication state are not client-editable.
- Removed direct creator provisioning of creator memberships and marketplace-admin membership.
- Added database triggers to reject creator reassignment and UPDATE/DELETE of append-only financial/event records.
- Expanded pgTAP coverage to include creator A/B reads, cross-creator update/reassignment attempts, forbidden ledger writes, membership self-provisioning and direct raw payment/webhook/payout/review privilege checks.

## Validation environment check

The available execution environment has Git but does not have the Supabase CLI, Docker or `psql`. No isolated free Supabase development project is currently connected/available in this workflow.

Therefore:
- SQL parsing was not performed by PostgreSQL.
- The migration was not applied anywhere.
- pgTAP tests were not executed.
- No fixture users, creators, products, payments or ledger entries were created.
- No production database writes were performed.

## Required before calling the foundation validated

1. Provision or connect an isolated free development Supabase project, or install Supabase CLI + Docker in a controlled local environment.
2. Generate a timestamped migration from the reviewed SQL; do not copy this review draft directly into production.
3. Apply the migration to the isolated database and resolve all SQL errors.
4. Build non-financial fixture identities for Creator A, Creator B, a customer, anonymous access and operations. Use actual JWT subject claims for RLS tests.
5. Run the expanded pgTAP suite plus the full discovery/review eligibility matrix.
6. Add tests for suspended memberships, cross-creator composite foreign keys, customer-safe order access, anonymous public catalogue access, immutable ledger/events, delivery eligibility, review self-rating, duplicate review, and admin privilege separation.
7. Run Supabase security/performance advisors and inspect effective grants and exposed schemas.
8. Only after test evidence and review, present a production migration for explicit approval.

## Explicit production safety

Do not run any of these SQL drafts or pgTAP tests against `owvvimydkjsjlrmnzvdi`. Do not insert test data into the live project. Do not modify `shop_*` tables, club-shop functions, Paystack endpoints, existing Auth users or club financial/order history. No Vercel dependency is introduced.


## Consolidated review candidate (2026-12-14)

A single ordered review candidate has been added:
- `kp-marketplace-foundation-consolidated.review.sql`
- It combines the original table/RLS/view definitions followed by the scoped hardening layer and additional raw-review/member privacy guards.
- It remains a review artifact, not a timestamped/deployable migration and has not been parsed or executed by PostgreSQL.

### Main-project read-only checks

Project `owvvimydkjsjlrmnzvdi` is active and reports PostgreSQL 17.11. The read-only catalogue check confirmed:
- `private` and `extensions` schemas exist.
- `pgcrypto` is installed.
- No `kp_*` tables exist in the inspected public/private table inventory.
- `anon` and `authenticated` do not have BYPASSRLS; `service_role` and `postgres` do.
- Existing public/private schema access is present; the candidate does not need to create or change existing club role assignments.
- The current migration history includes the existing Timau Union FC shop migrations; no marketplace migration is recorded.

The consolidated SQL has only been statically inspected for transaction boundaries, namespace scope, inclusion of the hardening triggers, and the added privacy guards. This is not SQL parser validation, dependency validation by PostgreSQL, or an RLS test.

### Outstanding blockers

- No PostgreSQL parser, Supabase CLI, Docker, or psql execution was available; pgTAP has not run.
- The current candidate is not a complete marketplace application foundation. Guarded server-side checkout/payment/webhook, inventory, delivery/collection, ledger, payout and review operations remain to be designed and implemented.
- Public-safe catalogue/review projections, customer-safe order access, storage policies, admin provisioning, and a complete effective-grant/function-owner audit remain outstanding.
- Product review raw table access is deliberately withheld from authenticated clients until a privacy-safe public projection is implemented.
- Creator membership reads are limited to a user's own membership and marketplace admins; there is no member directory.
- The existing critical advisory for `private.shop_checkout_rate_limits` (RLS disabled) remains a separate club-shop issue. It was not changed and is outside this marketplace migration. Do not auto-enable RLS without reviewing its privileged function access and required policy.

No production SQL, DDL, fixtures, or data writes were executed.


## Follow-up static review (2026-12-14)

- Removed a redundant second `BEGIN` from the consolidated review SQL. The file now has one explicit transaction boundary.
- Rechecked the main project read-only: project is `ACTIVE_HEALTHY`, PostgreSQL 17.11. No `kp_*` objects were found in the inspected public/private catalogue.
- Confirmed the existing `private.shop_checkout_rate_limits` table still has RLS disabled; it remains outside the KREATIVE POD scope and was not modified.
- The consolidated candidate is still **not deployable**. It has no customer-safe order projection, no public-safe product/review projection, no guarded server-side transaction functions, no trusted creator/admin provisioning workflow, and no complete effective privilege/function-owner review.
- Static review is not PostgreSQL parsing. No SQL was executed and no data or schema was changed.
