# Effective marketplace privileges and sequence inventory — batch 16

Read-only PostgreSQL 17.11.0.003 catalogue queries against Supabase project `owvvimydkjsjlrmnzvdi`. Scope: 11 marketplace relations, seven private marketplace functions, five relevant roles, and sequences in auth/private/public.

## Effective relation privilege matrix

Roles checked with PostgreSQL `has_table_privilege`: anon, authenticated, service_role, authenticator, postgres. Privileges checked: SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER.

- anon: SELECT only on public.kp_categories, public.kp_creators, public.kp_product_variants, public.kp_products and public.kp_variant_inventory; no other checked privileges on the 11 relations.
- authenticated: SELECT only on all seven public marketplace relations; no checked privileges on the four private marketplace relations.
- service_role: all seven checked table privileges on all seven public marketplace relations; no checked privileges on the four private marketplace relations.
- authenticator: no checked table privileges on any of the 11 relations.
- postgres: all seven checked table privileges on all 11 relations.

These are effective privilege function results for the named role identities. They do not simulate a JWT/PostgREST request or RLS row filtering. RLS remains an independent authorization layer.

## Effective function and schema privileges

Roles checked: anon, authenticated, service_role, authenticator, postgres. All seven functions are in private.

- anon and authenticator: no private schema USAGE and no EXECUTE on any of the seven functions.
- authenticated: private schema USAGE; EXECUTE on six functions (all except kp_initialize_variant_inventory).
- service_role: private schema USAGE but no EXECUTE on any of the seven functions.
- postgres: private schema USAGE and EXECUTE on all seven functions.

This is consistent with the captured explicit function ACLs and schema ACLs. It does not constitute a full privilege matrix for every object type in the database.

## Sequence inventory (auth, private, public)

The corrected query no longer assumes an owning column named `id`; it resolves ownership through pg_depend. Ten sequences were returned in the requested schemas:

| Schema | Sequence | Owner | Data type | Start / increment | Owned by |
|---|---|---|---|---|---|
| auth | refresh_tokens_id_seq | supabase_auth_admin | bigint | 1 / 1 | auth.refresh_tokens.id |
| private | analytics_events_id_seq | postgres | bigint | 1 / 1 | private.analytics_events.id |
| private | audit_events_id_seq | postgres | bigint | 1 / 1 | private.audit_events.id |
| private | club_financial_audit_id_seq | postgres | bigint | 1 / 1 | private.club_financial_audit.id |
| private | club_record_audit_id_seq | postgres | bigint | 1 / 1 | private.club_record_audit.id |
| private | homepage_hero_audit_id_seq | postgres | bigint | 1 / 1 | private.homepage_hero_audit.id |
| private | media_record_audit_id_seq | postgres | bigint | 1 / 1 | private.media_record_audit.id |
| private | sponsor_proposal_versions_id_seq | postgres | bigint | 1 / 1 | private.sponsor_proposal_versions.id |
| private | sponsor_workspace_audit_id_seq | postgres | bigint | 1 / 1 | private.sponsor_workspace_audit.id |
| private | tm_record_audit_id_seq | postgres | bigint | 1 / 1 | private.tm_record_audit.id |

All have increment 1, min 1, max 9223372036854775807, cache 1, no cycle. auth.refresh_tokens_id_seq has explicit SELECT/UPDATE/USAGE for postgres, supabase_auth_admin and dashboard_user. private.analytics_events_id_seq and private.audit_events_id_seq have explicit SELECT/UPDATE/USAGE for postgres. The other listed private sequences returned empty explicit ACL arrays (owner-default access). No marketplace-specific sequence was returned.

## Limitations and next extraction
- The sequence query scope was auth/private/public; only auth/private sequences were returned. This is a complete result for those schemas at query time, not a whole-database sequence inventory.
- Dependency manifest remains incomplete. The previous pg_depend query covered dependent relations/indexes and TOAST entries only. Next capture must cover all pg_depend class/refclass combinations for marketplace relation and function OIDs, with object identity via pg_describe_object, and include rewrite rules, triggers, policies, constraints, types, extensions and cross-schema references.
- No candidate SQL changes or production writes were made.
