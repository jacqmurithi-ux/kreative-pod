# Marketplace relation ACL evidence — batch 13 (2026-12-15)

Read-only production catalogue query against pg_class.relacl and has_table_privilege. Project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.0.003. Eleven scoped relations returned; every relation owner is `postgres`.

## Explicit ACL findings

For all four private relations — `private.kp_creator_application_notes`, `private.kp_inventory_events`, `private.kp_marketplace_admins`, `private.kp_marketplace_audit` — the explicit ACL contains only postgres, with DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE and UPDATE. Effective SELECT checks returned false for anon, authenticated and service_role.

For public relations, the explicit ACLs returned:
- `public.kp_categories`, `public.kp_creators`, `public.kp_product_variants`, `public.kp_products`, `public.kp_variant_inventory`: postgres full table privileges; anon SELECT; authenticated SELECT; service_role full table privileges.
- `public.kp_creator_applications` and `public.kp_creator_members`: postgres full table privileges; authenticated SELECT; service_role full table privileges; no anon entry.

The captured effective SELECT checks matched those explicit ACLs:
| Relation | anon SELECT | authenticated SELECT | service_role SELECT |
|---|---:|---:|---:|
| private.kp_creator_application_notes | false | false | false |
| private.kp_inventory_events | false | false | false |
| private.kp_marketplace_admins | false | false | false |
| private.kp_marketplace_audit | false | false | false |
| public.kp_categories | true | true | true |
| public.kp_creator_applications | false | true | true |
| public.kp_creator_members | false | true | true |
| public.kp_creators | true | true | true |
| public.kp_product_variants | true | true | true |
| public.kp_products | true | true | true |
| public.kp_variant_inventory | true | true | true |

## Important scope limitations
- The query returned explicit relation ACLs; it did not expand inherited privileges through role memberships for every privilege type.
- Effective privilege checks were performed for SELECT only, not INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN.
- Sequence ACLs are a separate inventory; prior scoped marketplace sequence query returned no matching kp_* sequences.
- Function ACLs and schema ACLs are separate and remain to be captured/reconciled.
- The query used `aclexplode(c.relacl)`, which reports explicit ACL entries only; NULL ACLs are not applicable to these returned marketplace tables, whose ACL values included owner grants.

No production writes or candidate SQL changes were made.
