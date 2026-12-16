# Existing checkout rate-limit table — read-only security assessment

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Relation: `private.shop_checkout_rate_limits`
- Purpose: document the existing Supabase security advisor finding. This is not a KREATIVE POD marketplace migration object and no remediation was applied.

## Read-only catalogue query

```sql
SELECT n.nspname AS schema_name,c.relname,c.relrowsecurity,c.relforcerowsecurity,
       pg_get_userbyid(c.relowner) AS owner_role,
       c.relacl::text AS raw_relation_acl,
       has_table_privilege('anon',c.oid,'SELECT') AS anon_select,
       has_table_privilege('anon',c.oid,'INSERT') AS anon_insert,
       has_table_privilege('anon',c.oid,'UPDATE') AS anon_update,
       has_table_privilege('anon',c.oid,'DELETE') AS anon_delete,
       has_table_privilege('authenticated',c.oid,'SELECT') AS authenticated_select,
       has_table_privilege('authenticated',c.oid,'INSERT') AS authenticated_insert,
       has_table_privilege('authenticated',c.oid,'UPDATE') AS authenticated_update,
       has_table_privilege('authenticated',c.oid,'DELETE') AS authenticated_delete,
       has_table_privilege('service_role',c.oid,'SELECT') AS service_select,
       has_table_privilege('service_role',c.oid,'INSERT') AS service_insert,
       has_table_privilege('service_role',c.oid,'UPDATE') AS service_update,
       has_table_privilege('service_role',c.oid,'DELETE') AS service_delete
FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='private'
  AND c.relname='shop_checkout_rate_limits'
  AND c.relkind='r';
```

## Captured result

| Attribute | Value |
|---|---|
| Schema / relation | private.shop_checkout_rate_limits |
| RLS enabled | false |
| FORCE RLS | false |
| Owner | postgres |
| Raw relation ACL | `{postgres=arwdDxtm/postgres}` |
| anon SELECT/INSERT/UPDATE/DELETE | false / false / false / false |
| authenticated SELECT/INSERT/UPDATE/DELETE | false / false / false / false |
| service_role SELECT/INSERT/UPDATE/DELETE | false / false / false / false |

## Assessment

The relation is in the non-exposed `private` schema and the captured ACL grants direct table privileges only to its owner. These facts do not establish whether application code accesses it through a SECURITY DEFINER routine, a privileged server-side connection, or another internal mechanism. PL/pgSQL body references are not reliably represented by dependency edges, so the next assessment must locate all routines and application functions that read/write this relation and inspect their full definitions, ownership, SECURITY DEFINER state, search_path, EXECUTE grants, and caller paths.

Do not enable RLS or grant API roles based only on the advisor flag. A change without a complete caller/policy analysis could break checkout rate limiting or weaken its protection. Keep this advisory separate from the KREATIVE POD migration delta and assess with the Timau Union FC checkout owner.

No production writes, grants, RLS changes, candidate SQL edits, admin provisioning, merges or deployments.
