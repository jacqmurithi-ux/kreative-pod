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

## CI evidence update (2026-12-14)

This section supersedes the earlier statements above that no PostgreSQL parsing or test execution has occurred. A disposable PostgreSQL 16 GitHub Actions harness is now available. It is CI-only and is not a Supabase project, does not incur a Supabase branch/project charge, and does not touch the production project.

Latest recorded successful runs for the creator workspace integration commit:
- Database kernel workflow: [49362915490](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49362915490) — completed successfully.
- Site validation workflow: [49362915720](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/49362915720) — completed successfully.

The database workflow type-checks the marketplace Edge Function, bootstraps minimal Supabase-like PostgreSQL roles and Auth helpers, and applies the review SQL in dependency order: foundation, onboarding addendum, operations kernel, event guards, reservation expiry, production completion eligibility, service-role wrappers, product media metadata/storage bucket, share attribution, checkout share attribution, verified reviews and discovery metrics. The checkout/payment/idempotency test suite completed successfully in that harness.

The harness is deliberately limited. It is PostgreSQL 16 with lightweight fixtures for roles, `auth.users`, `auth.uid()` and `storage.buckets`; it does not emulate Supabase Auth configuration, PostgREST, the Storage API, Edge Function runtime/secrets, Paystack, Cloudflare Turnstile or production RLS/security advisors. Passing this workflow is evidence of SQL execution and selected database invariants only, not production readiness.

## Migration assembly gate — still blocked

No timestamped production migration has been created. No SHA-256 checksum is therefore claimed for a deployable migration. The current review inputs remain separate files with their own transaction wrappers and review-only headers; they must not be concatenated blindly.

The following gaps must be closed before the final migration can be labelled a release candidate:

1. Complete the Stage 1 onboarding/import path. The addendum itself states that the import worker, safe projections, trusted admin bootstrap and associated tests remain outstanding.
2. Complete creator fulfilment transition operations, delivery/collection confirmation and customer-safe order tracking.
3. Complete refund, return and dispute reconciliation, including compensating stock and ledger events and later ledger holds.
4. Complete payout batch creation, cutoff/minimum rules, approval separation, transfer execution and reconciliation.
5. Complete safe public catalogue/product/review projections and customer-safe order APIs; reconcile their exact columns and grants with the creator dashboard and catalogue Edge Function.
6. Replace capped in-memory catalogue filtering/ranking with bounded database-side filtering, sorting and pagination suitable for growth; add public API abuse controls.
7. Complete creator/admin provisioning and verify marketplace role separation against the actual Auth/RLS model.
8. Complete media validation beyond MIME/size/signature: image dimensions, decompression limits, EXIF handling, safe derivatives and moderation workflow compatible with Supabase Free.
9. Add runtime integration tests for share-token creation/resolution/revocation, creator-first product landing, mixed-creator checkout attribution, webhook retries and conversion deduplication.
10. Verify Supabase Auth Site URL and exact redirect allow-list, Edge Function secrets, Storage behavior, Paystack test checkout/webhook and Cloudflare Turnstile in the target project before release.
11. Build and rehearse deterministic legacy shop import, dry-run manifest and row/amount/stock/fulfilment reconciliation. Historical payments must remain historical and must not generate new earnings; donations remain separate.
12. Review all SECURITY DEFINER owners/search paths, effective grants, RLS policies, trigger ownership, indexes, constraints and exposed views against Supabase PostgreSQL 17.11—not only the PostgreSQL 16 harness.

## Production boundary reaffirmed

The main Supabase project `owvvimydkjsjlrmnzvdi` remains read-only and unchanged by this work. No marketplace SQL has been applied there; no `kp_*` production tables have been created; no legacy shop data imported; no Edge Function or webhook deployed; no Auth redirect or payment secrets changed; no Pages deployment or PR merge performed. The existing `club-shop`, shop history, customer records, Paystack configuration and donations remain untouched.

The next database deliverable is one reviewed, ordered, timestamped migration artifact plus a manifest containing its SHA-256, source commit, test-run IDs, exact production impact, import/rollback sequence and post-deploy verification. It will be labelled release-ready only after the blockers above are either implemented and tested or explicitly removed from the agreed launch scope with the resulting behavior documented.
