-- KREATIVE POD — SINGLE RELEASE CANDIDATE (REVIEW ONLY)
-- This is a psql include manifest, not a production migration approval.
-- Run with: psql -v ON_ERROR_STOP=1 -f this_file
-- Every included SQL file is kept as an individually reviewable component.
-- Component tests are executed by the GitHub Actions workflow after inclusion.
-- No production SQL has been executed. Do not apply to the live Supabase project.

\set ON_ERROR_STOP on
\ir ../../docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql
\ir ../../docs/review-drafts/kp-marketplace-stage1-onboarding-migration-addendum.review.sql
\ir 20261215_kp_legacy_shop_archive_import.review.sql
\ir 20261214_kp_operations_kernel.review.sql
\ir 20261214_kp_operations_event_guards.review.sql
\ir 20261215_kp_legacy_shop_materializer.review.sql
\ir 20261215_kp_customer_order_history.review.sql
\ir 20261214_kp_reservation_expiry.review.sql
\ir 20261214_kp_production_completion_eligibility.review.sql
\ir 20261214_kp_service_rpc_wrappers.review.sql
\ir 20261214_kp_product_media_storage.review.sql
\ir 20261214_kp_share_attribution.review.sql
\ir 20261214_kp_share_checkout_attribution.review.sql
\ir 20261214_kp_verified_reviews.review.sql
\ir 20261214_kp_product_discovery_metrics.review.sql
\ir 20261215_kp_creator_workspace_read_api.review.sql
