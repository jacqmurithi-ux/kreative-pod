# Production index definitions and dependencies — batch 002

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Scope: indexes on kp_*/shop_* relations; sorted by schema/table/index; LIMIT 10 OFFSET 10.
- Catalogs: pg_index, pg_class, pg_namespace, pg_depend.
- Ten dependency rows returned. Duplicate rows retained from pg_depend join.

| Table | Index | Owner | Definition | deptype | Referenced catalog | Referenced OID |
|---|---|---|---|---|---|---:|
| private.shop_checkout_rate_limits | shop_checkout_rate_limits_window_idx | postgres | CREATE INDEX shop_checkout_rate_limits_window_idx ON private.shop_checkout_rate_limits USING btree (window_started_at) | a | pg_class | 21767 |
| public.kp_categories | kp_categories_pkey | postgres | CREATE UNIQUE INDEX kp_categories_pkey ON public.kp_categories USING btree (id) | i | pg_constraint | 22214 |
| public.kp_categories | kp_categories_slug_key | postgres | CREATE UNIQUE INDEX kp_categories_slug_key ON public.kp_categories USING btree (slug) | i | pg_constraint | 22216 |
| public.kp_creator_applications | kp_creator_applications_applicant_user_id_key | postgres | CREATE UNIQUE INDEX kp_creator_applications_applicant_user_id_key ON public.kp_creator_applications USING btree (applicant_user_id) | i | pg_constraint | 22142 |
| public.kp_creator_applications | kp_creator_applications_pkey | postgres | CREATE UNIQUE INDEX kp_creator_applications_pkey ON public.kp_creator_applications USING btree (id) | i | pg_constraint | 22140 |
| public.kp_creator_applications | kp_creator_applications_review_idx | postgres | CREATE INDEX kp_creator_applications_review_idx ON public.kp_creator_applications USING btree (status, created_at) | a | pg_class | 22122 |
| public.kp_creator_applications | kp_creator_applications_review_idx | postgres | CREATE INDEX kp_creator_applications_review_idx ON public.kp_creator_applications USING btree (status, created_at) | a | pg_class | 22122 |
| public.kp_creator_members | kp_creator_members_pkey | postgres | CREATE UNIQUE INDEX kp_creator_members_pkey ON public.kp_creator_members USING btree (creator_id, user_id) | i | pg_constraint | 22090 |
| public.kp_creator_members | kp_creator_members_user_idx | postgres | CREATE INDEX kp_creator_members_user_idx ON public.kp_creator_members USING btree (user_id, status) | a | pg_class | 22079 |
| public.kp_creator_members | kp_creator_members_user_idx | postgres | CREATE INDEX kp_creator_members_user_idx ON public.kp_creator_members USING btree (user_id, status) | a | pg_class | 22079 |

## Interpretation and limitations

- deptype i rows associate indexes with constraints; deptype a rows represent automatic dependencies on the indexed relation/columns.
- Duplicate dependency rows are retained as returned. Do not treat ten rows as ten distinct indexes.
- The private.shop_checkout_rate_limits relation is present in this evidence; this is catalog evidence only and does not authorize changing it.
- OIDs are database-local and not stable cross-database identifiers.
- This is a bounded page only; continue with OFFSET 20 and reconcile all definitions against the protected export.
- No production writes, grants, revokes or candidate migrations were executed.
