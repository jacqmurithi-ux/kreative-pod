# Marketplace user-trigger definitions — batch 41

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL: 17.11
- Scope: non-internal triggers on `kp_%` relations in public/private schemas.
- Returned one user trigger. The query returned no additional rows.

## Query

```sql
SELECT n.nspname AS schema_name, c.relname AS table_name,
       t.tgname, t.tgenabled,
       pg_get_triggerdef(t.oid, true) AS trigger_definition,
       p.oid AS function_oid,
       pn.nspname AS function_schema, p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS function_arguments
FROM pg_trigger t
JOIN pg_class c ON c.oid=t.tgrelid
JOIN pg_namespace n ON n.oid=c.relnamespace
JOIN pg_proc p ON p.oid=t.tgfoid
JOIN pg_namespace pn ON pn.oid=p.pronamespace
WHERE NOT t.tgisinternal
  AND n.nspname IN ('public','private')
  AND c.relname LIKE 'kp_%'
ORDER BY n.nspname,c.relname,t.tgname;
```

## Exact returned record

| Schema | Table | Trigger | Enabled | Function OID | Function |
|---|---|---|:---:|---:|---|
| public | kp_product_variants | kp_variant_inventory_initialize | O | 22331 | private.kp_initialize_variant_inventory() |

Trigger definition:

```sql
CREATE TRIGGER kp_variant_inventory_initialize
AFTER INSERT ON kp_product_variants
FOR EACH ROW
EXECUTE FUNCTION private.kp_initialize_variant_inventory()
```

## Interpretation

The trigger is enabled in origin mode (`O`) and initializes a row in `public.kp_variant_inventory` after each inserted product variant. This trigger and the variant-level inventory relation must be preserved exactly during any future migration. This is the one user-defined trigger returned by the stated scope query; internal constraint triggers are excluded by `NOT t.tgisinternal`.

No production writes, candidate SQL changes, admin provisioning, merges or deployments.
