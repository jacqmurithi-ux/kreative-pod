# Production policy role resolution — batch 27

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Source: read-only query against `pg_roles`.
- Scope: role OIDs referenced by the marketplace policy captures.
- No application data queried; no production writes.

## Exact query

```sql
select oid, rolname, rolcanlogin, rolsuper, rolinherit,
       rolcreaterole, rolcreatedb, rolbypassrls
from pg_roles
where oid in (16480, 16481)
order by oid;
```

## Exact returned role records

| OID | Role | LOGIN | SUPERUSER | INHERIT | CREATEROLE | CREATEDB | BYPASSRLS |
|---:|---|---|---|---|---|---|---|
| 16480 | anon | false | false | true | false | false | false |
| 16481 | authenticated | false | false | true | false | false | false |

## Policy mapping

- Policy role OID `16480` resolves to `anon`.
- Policy role OID `16481` resolves to `authenticated`.
- Policies listing both OIDs apply to both `anon` and `authenticated`.
- Neither role has LOGIN, SUPERUSER, CREATEROLE, CREATEDB or BYPASSRLS in this catalogue result; both have INHERIT enabled.

## Completeness boundary

This resolves the two role OIDs used in the captured marketplace policies. It is not the full role-membership graph, effective privilege matrix, or default-privilege reconciliation. No SHA-256 checksum is asserted.