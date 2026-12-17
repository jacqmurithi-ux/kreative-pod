# Production constraint evidence — batch 026 (constraint ordinals 251–260)

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only source: `pg_constraint`, `pg_class`, `pg_namespace`, `pg_get_constraintdef`.
- Catalog total at capture: 517 constraints in public/private; page 251–260.
- Deterministic order: schema, relation name, constraint name, constraint OID.
- Exact constraint/relation OIDs, referenced relation OIDs, key attribute numbers, validation/deferral/inheritance flags and definitions retained.

| Ordinal | Constraint OID | Relation (OID) | Name | Type | conrelid | confrelid | conkey | confkey | Validated | Deferrable | Initially deferred | Local | Inheritance count | No inherit | Definition |
|---:|---:|---|---|:---:|---:|---:|---|---|:---:|:---:|:---:|:---:|---:|:---:|---|
| 251 | 21306 | `public.blog_articles` (21283) | blog_articles_created_by_fkey | f | 21283 | 16495 | {12} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 252 | 21295 | `public.blog_articles` (21283) | blog_articles_excerpt_check | c | 21283 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (length(excerpt) <= 500) |
| 253 | 21303 | `public.blog_articles` (21283) | blog_articles_pkey | p | 21283 | 0 | {1} | — | yes | no | no | yes | 0 | yes | PRIMARY KEY (id) |
| 254 | 21293 | `public.blog_articles` (21283) | blog_articles_slug_check | c | 21283 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text AND length(slug) <= 120) |
| 255 | 21305 | `public.blog_articles` (21283) | blog_articles_slug_key | u | 21283 | 0 | {2} | — | yes | no | no | yes | 0 | yes | UNIQUE (slug) |
| 256 | 21299 | `public.blog_articles` (21283) | blog_articles_status_check | c | 21283 | 0 | {10} | — | yes | no | no | yes | 0 | no | CHECK (status = ANY (ARRAY['draft'::text, 'published'::text, 'unpublished'::text])) |
| 257 | 21294 | `public.blog_articles` (21283) | blog_articles_title_check | c | 21283 | 0 | {3} | — | yes | no | no | yes | 0 | no | CHECK (length(btrim(title)) >= 3 AND length(btrim(title)) <= 180) |
| 258 | 21311 | `public.blog_articles` (21283) | blog_articles_updated_by_fkey | f | 21283 | 16495 | {13} | {2} | yes | no | no | yes | 0 | yes | FOREIGN KEY (updated_by) REFERENCES auth.users(id) ON DELETE SET NULL |
| 259 | 21329 | `public.blog_site_content` (21318) | blog_site_content_body_check | c | 21318 | 0 | {4} | — | yes | no | no | yes | 0 | no | CHECK (length(body) <= 5000) |
| 260 | 21385 | `public.blog_site_content` (21318) | blog_site_content_content_type_check | c | 21318 | 0 | {2} | — | yes | no | no | yes | 0 | no | CHECK (content_type = ANY (ARRAY['sponsor'::text, 'announcement'::text, 'branding'::text, 'hero'::text, 'partner_image'::text])) |

- All ten rows are validated, non-deferrable, non-deferred, local, with inheritance count zero; flags shown per row.
- Definitions are direct `pg_get_constraintdef(oid, true)` results; no definitions inferred.
- OIDs are cluster-local; reconcile qualified identities and definitions against the protected PostgreSQL 17.11 schema-only export.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
