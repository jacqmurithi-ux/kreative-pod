# Production routine inventory reconciliation — 2026-12-17

## Scope and source

- Supabase project: `owvvimydkjsjlrmnzvdi`
- Production PostgreSQL: 17.11
- Catalog scope: routines in schemas `public` and `private`
- Live read-only catalog inventory re-run on 2026-12-17 using `pg_proc`, `pg_namespace`, `pg_get_function_identity_arguments`, and the established ordering `nspname, proname, identity arguments, OID`.

## Live catalog result

| Schema | Routines |
|---|---:|
| `private` | 58 |
| `public` | 108 |
| **Total** | **166** |

The live query returned a contiguous ordinal inventory from 1 through 166. Its first identity is `private.blog_can_manage()`; its last identity is `public.treasurer_submit_requisition(...)`. The final five identities (162–166) were independently returned by the bounded live query and match the saved batch 034–035 evidence.

## Persisted evidence-file reconciliation

GitHub directory listing on branch `feat/creator-workspace-supabase-foundation` returned 55 evidence files, including 35 files named for routine extraction.

| Saved evidence set | Files | Coverage | Treatment |
|---|---:|---:|---|
| `production-routines-20261216.batch-001.md` through `batch-019.md` | 19 | 1–95 by five-row page sequence | Valid five-routine pages; headings are page-local 1–5, identities retained |
| `production-routines-20261216.batch-020-anomaly.md` | 1 | OFFSET 95 query anomaly | Excluded from the valid definition count; file itself records six returned rows despite LIMIT 5 |
| `production-routines-20261216.batch-021.md` through `batch-025.md` | 5 | 96–120 | Valid global-ordinal pages |
| `production-routines-20261216.batch-026.md` through `batch-030.md` | 5 | 121–145 | Valid global-ordinal pages |
| `production-routines-20261217.batch-031.md` | 1 | 146–150 | Valid global-ordinal page |
| `production-routines-20261217.batch-032.md` through `batch-034.md` | 3 | 151–165 | Valid global-ordinal pages |
| `production-routines-20261217.batch-035.md` | 1 | 166 | Valid final single-row page |

**Coverage arithmetic:** 19 × 5 = 95; batches 021–034 contain 14 × 5 = 70; batch 035 contains 1. Total valid saved definitions = 95 + 70 + 1 = **166**. The anomaly file is deliberately excluded.

The first 19 pages use page-local headings 1–5, not global ordinals. Their file sequence and identity ordering are consistent with the live catalog's first 95 entries; the later evidence pages explicitly record global ordinal ranges. The anomalous batch-020 output is not treated as a second valid page or as evidence of additional routines.

## Verification boundaries

- All four most recent files (batches 032–035) were fetched back from GitHub and their expected routine headings, full definition markers, and completeness notes were checked.
- The evidence directory listing confirmed all 35 routine-named files are present on the branch.
- The live catalog count is 166 (58 private, 108 public).
- This is a **coverage reconciliation**, not a byte-for-byte reconciliation of all 166 definitions against a protected `pg_dump` export. Exact signatures/OIDs and definitions must still be reconciled to the authorized PostgreSQL 17.11 schema-only export when obtained.
- Ordinals are query page coordinates and may shift if catalog contents change.
- The evidence does not certify ACL/default ACL completeness, dependency closure, or production release readiness.

## Next ACL evidence step

Continue with bounded per-routine ACL extraction. Preserve raw `proacl` (including NULL), expand effective default ACL semantics with `acldefault('f', proowner)` only for analysis, and record grantor, grantee, privilege, grantability, schema USAGE, and effective EXECUTE separately. Reconcile `pg_default_acl`, role memberships and inherited paths in distinct evidence sets.
