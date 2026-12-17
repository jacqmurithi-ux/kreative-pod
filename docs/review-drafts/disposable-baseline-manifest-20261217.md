# KREATIVE POD — Disposable marketplace baseline manifest

- Version: **0.1-draft**
- Date: 2026-12-17
- Status: **INCOMPLETE / NOT APPROVED / NOT REPLAYABLE**
- Purpose: inventory the available evidence for constructing the disposable local Supabase baseline required by PR #9.
- Production project: `owvvimydkjsjlrmnzvdi`, PostgreSQL 17.11. All cited production inspection is read-only.
- PR #1: open, Draft. PR #9: open, Draft. No production change is authorized by this manifest.

## 1. Immutable source snapshots and checksum convention

Each source below was read at the named branch-tip snapshot. The listed checksum is GitHub's **Git blob SHA-1** (Git object ID), not a SHA-256 digest of raw file bytes. This provides Git object traceability, but does **not** satisfy the independent SHA-256 requirement. The snapshot commit is not necessarily the historical commit that first added the file.

| Snapshot branch | Snapshot commit |
|---|---|
| `feat/creator-workspace-supabase-foundation` (PR #1) | `6860268b27d1063f6e8d3f6d0a92871ad7a2b6f4` |
| `feature/marketplace-product-media` (PR #9) | `64dbb3d8aae106b5d264559bf5307c98479d6ba5` |

## 2. Marketplace schema facts currently supported

The PR #1 live-schema reconciliation reports seven deployed public marketplace tables:

| Deployed object | Evidence-backed fact |
|---|---|
| `public.kp_creators` | Existing creator records/IDs must be preserved |
| `public.kp_creator_members` | Existing memberships/IDs must be preserved |
| `public.kp_creator_applications` | Deployed |
| `public.kp_categories` | Deployed |
| `public.kp_products` | Deployed |
| `public.kp_product_variants` | Deployed; variant model is authoritative |
| `public.kp_variant_inventory` | Deployed; keyed by `variant_id`, stores on-hand/reserved quantities |

That dated report states: 47 constraints, 19 indexes, 16 RLS policies, one non-internal trigger and seven `private.kp_*` functions. It reports RLS enabled on all seven tables and FORCE RLS disabled. These are reported counts, not fresh raw catalogue results or complete definitions.

The report identifies the composite product/creator key `kp_products(id, creator_id)`, referenced by `kp_product_variants(product_id, creator_id)`. Variant attributes include `sku`, `size_label`, `color_label`, `attributes jsonb` and optional `price_override_kes`. Product-level `kp_inventory` is not the deployed model and must not be introduced as a second inventory authority.

The private-function evidence identifies these marketplace helpers: `private.kp_is_creator_member`, `private.kp_is_marketplace_admin`, `private.kp_review_creator_application`, `private.kp_review_product`, `private.kp_submit_product_for_review`, `private.kp_initialize_variant_inventory`, `private.kp_adjust_variant_inventory`. Exact signatures, owners, ACLs, definitions and dependencies still require reconciliation.

## 3. Production evidence inventory

All files in this table were present at PR #9 snapshot commit `64dbb3d8aae106b5d264559bf5307c98479d6ba5`.

| Evidence file | Git blob SHA-1 |
|---|---|
| `evidence/production-default-acl-2026-12-16.md` | `bc3f94328f65daa088e2c8f18c27b8b4b715ba5a` |
| `evidence/production-extension-inventory-2026-12-16.batch-12.md` | `95b729475da513697c61a5ea5449cf48568ba006` |
| `evidence/production-extension-owned-object-inventory-2026-12-16.md` | `3bd9807c7ca84d83ae794c6ce123dbf76e3c39e6` |
| `evidence/production-extension-owned-objects-2026-12-16.complete-catalogue-pages.md` | `97ee6432ac2bb5310519a11f2d5a1a19eea40e9e` |
| `evidence/production-function-definitions-2026-12-16.batch-13a.md` | `a1ef17121e737b4dab75cb3ed22117404a0467a3` |
| `evidence/production-function-definitions-2026-12-16.batch-13b.md` | `85f9b329c616b6eeeb7e08b918dd0abf4bcf3bb4` |
| `evidence/production-marketplace-dependencies-2026-12-16.group-a1-kp-categories.md` | `99924166571e8fae8079e7c2b2631a147b148759` |
| `evidence/production-marketplace-dependency-probe-2026-12-16.incomplete.md` | `63cf294279354414b812deaac309a4ad95641a02` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15a.md` | `3b31a7643f42487542a839996618e108868a09be` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15b.md` | `2d4650c6403838f045b12f119ad62d82885be8a4` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15c.md` | `d3bd60a968587a4abf3ca58377bac4e3511afcde` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15d.md` | `fe66afdd6836f6d88612043f02731d1a23a66005` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15e.md` | `c44813d40721debbd8f2dde2fa37aa354bacc506` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15f.md` | `f65c61e0b0949c121a1afa2da279aef1047e55e8` |
| `evidence/production-private-function-definitions-2026-12-16.batch-15g.md` | `4db5e378c014995569595d2d7cf89d0cf9a81f44` |
| `evidence/production-private-function-effective-execute-2026-12-16.batch-15a.md` | `fe902b3e626c4cf36ad17da85d49b29fac456377` |
| `evidence/production-private-function-effective-execute-2026-12-16.complete.md` | `30e08526fb256c0aa79bb6f8cd2c32ca72bf9496` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14a.md` | `9ea51afbd4b733e4169d5b526cba5f7652196294` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14b.md` | `945827ebf68b32509fd7e4c95dae0cd4489493de` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14c.md` | `a0fc5cf96627de91719a7fd46118a773514c3a42` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14d.md` | `6238bfcd6bcf36097cc92cf4394cf9e2befcc43e` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14e.md` | `8e3e6ae41c6aee90b5b50f7b6a017f9d3dc1f48d` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14f.md` | `a50505de40f01d10884eae7cdca5e0c41f74c6bd` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14g.md` | `c7218d53f79f8d1d5a5488641c0b9c9bec306001` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14h.md` | `e0ab8b3cb6287f1a6a440f34cf153f6086fd88e8` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14i.md` | `f24e1a71de8a6a09107593954c888da1174d840d` |
| `evidence/production-public-function-definitions-2026-12-16.batch-14j.md` | `6f4f0a30befea9d5ebd8039ce5cad3ec89113d13` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p00.md` | `57c425670a04b1c119561b80af8a080c8b716044` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p01.md` | `16b2e61ccb948e470d243f94c18c736ce5379e9a` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p02.md` | `49741577638ca8dc528f1c6f9f683c34745834fe` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p03.md` | `c6ee5ac5791e2e4c5e1bebd56f98c331f035856f` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p04.md` | `c31c7a007684c5f695ddf6adc8b3875d6f54e02b` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p05.md` | `fed7f17ffe690076a95d5b583bcc086161f8d141` |
| `evidence/production-public-function-definitions-2026-12-16.batch-p06.md` | `d14d4483124b2bff62e6987a4d71a8fc87d320b9` |
| `evidence/production-public-function-effective-execute-aggregate-2026-12-16.md` | `e20ba6433601d6bda89bafa79b29b5ddd174a4b5` |
| `evidence/production-role-memberships-effective-function-execute-sample-2026-12-16.md` | `83875a30fe8d41c198cafbb63d5b6c7907f4a393` |

PR #1 review files were read at snapshot commit `6860268b27d1063f6e8d3f6d0a92871ad7a2b6f4`:

| Source file | Git blob SHA-1 |
|---|---|
| `docs/review-drafts/live-schema-reconciliation-20261215.md` | `b7f7af78de90c53c7fd439176647b06b37b5f8b5` |
| `docs/review-drafts/foundation-validation-status.md` | `cb72c38f2ef970974928c4156e5d7d5a7f7db9f2` |
| `docs/review-drafts/kp-marketplace-foundation-consolidated.review.sql` | `ef2e8fcd4e2c262c141428b58330cceca6040fe1` |

## 4. PR #9 media candidate and required baseline mappings

At PR #9 snapshot commit `64dbb3d8aae106b5d264559bf5307c98479d6ba5`:

| Candidate file | Git blob SHA-1 |
|---|---|
| `supabase/migrations/20261217090000_marketplace_product_media.sql` | `bb072ac9108bb426c24c6d93c95f72083f6599d6` |
| `supabase/migrations/20261217100000_review_product_media_rpc.sql` | `b34f0b1f4155c1e4e7b01c91de6a518433e2a685` |
| `supabase/migrations/20261217110000_product_media_review_queue.sql` | `3e06533f0dd08e3d4ba730db6a89a9ba7c5997ea` |
| `supabase/tests/marketplace_product_media_security.sql` | `ad4d094097ce90df05a9b95a03fa77b5f7a36d2e` |

The media migration refers to `public.kp_products`, `public.kp_creators`, their exact key/index definitions and status columns; `private.kp_is_creator_member(uuid)`; `private.kp_is_marketplace_admin()`; `auth.uid()`; and Storage objects/functions `storage.buckets`, `storage.objects`, `storage.foldername(text)`. Each reference must be mapped to the verified baseline object/signature. The migration attempts to create a unique index on `kp_products(id, creator_id)`; first determine whether an equivalent unique index/constraint already exists. Do not assume it is needed.

## 5. Unresolved differences / missing baseline evidence

1. No protected PostgreSQL 17.11 schema-only export, export provenance or matching SHA-256 manifest is present in the inspected PR #9 evidence inventory.
2. Complete relation/column/constraint/index/trigger/policy definitions and OID-qualified identities are not co-located with the PR #9 evidence. The PR #1 reconciliation provides high-level counts and selected facts, not a complete replayable schema.
3. The marketplace dependency probe is explicitly incomplete; incoming/outgoing dependencies across all object classes and complete qualified identities are not resolved.
4. ACL coverage is incomplete: default ACL evidence, one role-membership sample and a private-function effective EXECUTE matrix do not form a complete schema/table/column/sequence/routine ACL and effective privilege matrix across relevant roles.
5. Public/private routine definition batches exist, but this manifest does not certify a complete reconciliation of every signature, owner, language, SECURITY DEFINER flag, search_path, ACL and dependency.
6. Extension and extension-owned-object evidence exists but is not reconciled against an exact schema export and extension versions.
7. The 7-table / 47-constraint / 19-index / 16-policy / 1-trigger / 7-private-function counts are dated reported counts, not a fresh complete raw catalogue export.
8. The consolidated foundation SQL is explicitly a review candidate marked NOT APPROVED / NOT VALIDATED / DO NOT EXECUTE. It is not the deployed baseline and must not be replayed as one.
9. No exact disposable baseline has been reconstructed or parsed by PostgreSQL 17.11; no candidate delta has been replayed against it.
10. Git blob SHA-1 values above are traceability checksums only. Independent SHA-256 values are outstanding.

## 6. Acceptance checklist for baseline v1.0

- [ ] Protected PostgreSQL 17.11 schema-only export with provenance, export command/options and source identity.
- [ ] Independently computed SHA-256 for exact export bytes and every included evidence artifact.
- [ ] Complete schema/relation/column inventory (types, defaults, identity/generated properties, nullability, collations).
- [ ] Complete constraints, indexes, triggers and RLS policies with exact definitions and object identities.
- [ ] Complete schema/relation/column/sequence/routine ACLs, default ACLs, role memberships and effective privileges.
- [ ] Complete public/private routine inventory: definitions, owners, languages, SECURITY DEFINER, search_path, ACLs and dependencies.
- [ ] Complete extension/version and extension-owned-object inventory.
- [ ] Complete incoming/outgoing dependency closure for the seven marketplace tables and every object touched by the media migrations.
- [ ] Explicit mapping of every PR #9 media migration reference to verified baseline object/column/signature.
- [ ] PostgreSQL 17.11 disposable reconstruction and candidate-delta replay with no replacement of deployed marketplace or Timau shop objects.
- [ ] Independent review and approval of this exact manifest version and its SHA-256 checksums.

## 7. Execution boundary

Until baseline v1.0 is complete and reviewed: do not add/run the local Supabase integration workflow, create Auth identities or Storage objects, connect test accounts to hosted Supabase, apply SQL, or modify production. Keep PR #9 and PR #1 Draft. Keep the Timau Union FC shop, Storage buckets, checkout, Paystack, orders, customer accounts, inventory and donations untouched.

**Next task:** locate/produce the protected schema-only export and finish deterministic catalogue, ACL and dependency reconciliation. Then revise this document to v1.0 with independently verified SHA-256 values. Only reviewed v1.0 permits building the disposable local Supabase baseline and four-identity Auth/Storage job.
