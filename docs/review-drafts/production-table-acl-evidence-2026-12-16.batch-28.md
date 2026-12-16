# Production marketplace table ACL evidence — batch 28

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Source: read-only catalogue queries against `pg_class`, `pg_namespace`, `aclexplode`, and `pg_roles`.
- No application rows queried; no production writes.

## Query

```sql
select n.nspname schema_name,c.relname object_name,
       coalesce(gr.rolname,'PUBLIC') grantee,
       case x.grantor when 0 then 'PUBLIC/implicit'
            else pg_get_userbyid(x.grantor) end grantor,
       x.privilege_type,x.is_grantable
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
cross join lateral aclexplode(
  coalesce(c.relacl,acldefault('r',c.relowner))
) x
left join pg_roles gr on gr.oid=x.grantee
where (n.nspname='public' and c.relname in
 ('kp_categories','kp_creator_applications','kp_creator_members',
  'kp_creators','kp_products','kp_product_variants','kp_variant_inventory'))
   or (n.nspname='private' and c.relname in
 ('kp_marketplace_admins','kp_creator_application_notes',
  'kp_marketplace_audit','kp_inventory_events'))
order by n.nspname,c.relname,grantee,x.privilege_type;
```

## Captured ACL facts

- The four private relations `private.kp_marketplace_admins`,
  `private.kp_creator_application_notes`, `private.kp_marketplace_audit`,
  and `private.kp_inventory_events` returned privileges only for `postgres`:
  DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE and UPDATE.
  All were non-grantable and granted by postgres.
- The seven public relations returned full object privileges for `postgres`
  and `service_role`: DELETE, INSERT, MAINTAIN, REFERENCES, SELECT,
  TRIGGER, TRUNCATE and UPDATE. All were non-grantable and granted by postgres.
- `anon` and `authenticated` received SELECT on:
  `kp_categories`, `kp_creators`, `kp_products`,
  `kp_product_variants`, and `kp_variant_inventory`.
- `authenticated` received SELECT on `kp_creator_applications` and
  `kp_creator_members`; `anon` did not appear for those two relations.
- No non-owner grant options appeared in the returned rows.
- The output included the owner ACL records as individual privilege rows.

## Verification boundary

This is relation-level ACL evidence for the 11 scoped marketplace relations.
It does not establish effective privileges through role memberships, schema
USAGE/CREATE, function EXECUTE ACLs, sequence ACLs, default privileges, or
privileges inherited through PUBLIC. Those require separate captures.
No SHA-256 checksum is asserted.