# Production relation dependency evidence — focused object 001

- Capture date: 2026-12-17; project `owvvimydkjsjlrmnzvdi`; PostgreSQL 17.11.
- Read-only catalog source: `pg_class`, `pg_namespace`, `pg_depend`, and `pg_describe_object`.
- Exact relation: `private.club_financial_audit`; relation OID 18070; relkind `r`; owner `postgres`.
- Scope: dependencies recorded in `pg_depend` where `refclassid = pg_class` and `refobjid = 18070`.
- Each row preserves dependent catalog, dependent OID/subobject, referenced catalog/OID/subobject, dependency type and dependent description.

| Dependent catalog | Dependent OID | Dependent subobject | Referenced catalog | Referenced OID | Referenced subobject | Type | Description |
|---|---:|---:|---|---:|---:|:---:|---|
| pg_type | 18072 | 0 | pg_class | 18070 | 0 | i | type private.club_financial_audit |
| pg_class | 18069 | 0 | pg_class | 18070 | 1 | i | sequence private.club_financial_audit_id_seq |
| pg_class | 18079 | 0 | pg_class | 18070 | 0 | i | toast table pg_toast.pg_toast_18070 |
| pg_attrdef | 18073 | 0 | pg_class | 18070 | 5 | a | default value for column old_data of table private.club_financial_audit |
| pg_attrdef | 18074 | 0 | pg_class | 18070 | 6 | a | default value for column new_data of table private.club_financial_audit |
| pg_attrdef | 18075 | 0 | pg_class | 18070 | 9 | a | default value for column is_admin_override of table private.club_financial_audit |
| pg_attrdef | 18076 | 0 | pg_class | 18070 | 11 | a | default value for column created_at of table private.club_financial_audit |
| pg_constraint | 18077 | 0 | pg_class | 18070 | 5 | a | constraint club_financial_audit_old_data_check on table private.club_financial_audit |
| pg_constraint | 18077 | 0 | pg_class | 18070 | 5 | n | constraint club_financial_audit_old_data_check on table private.club_financial_audit |
| pg_constraint | 18078 | 0 | pg_class | 18070 | 6 | a | constraint club_financial_audit_new_data_check on table private.club_financial_audit |
| pg_constraint | 18078 | 0 | pg_class | 18070 | 6 | n | constraint club_financial_audit_new_data_check on table private.club_financial_audit |
| pg_constraint | 18082 | 0 | pg_class | 18070 | 1 | a | constraint club_financial_audit_pkey on table private.club_financial_audit |
| pg_constraint | 18083 | 0 | pg_class | 18070 | 2 | a | constraint club_financial_audit_actor_user_id_fkey on table private.club_financial_audit |
| pg_constraint | 18088 | 0 | pg_class | 18070 | 3 | a | constraint club_financial_audit_expense_id_fkey on table private.club_financial_audit |
| pg_constraint | 18259 | 0 | pg_class | 18070 | 12 | a | constraint club_financial_audit_treasurer_record_id_fkey on table private.club_financial_audit |
| pg_policy | 18093 | 0 | pg_class | 18070 | 0 | a | policy club_financial_audit_no_direct_access on table private.club_financial_audit |

## Interpretation and limits

- This is one exact relation object, not a relation inventory page or complete dependency graph.
- The two check constraints appear with both automatic (`a`) and normal (`n`) dependency types in the catalog; both rows are retained rather than deduplicated.
- The sequence edge is a dependency of `private.club_financial_audit_id_seq` on the relation's column 1.
- These are catalog edges only. Routine source references and dynamic SQL are not implied by this relation-side extraction.
- The relation's referenced-object side (objects that this table itself depends on, such as FK targets and column types) is a separate query direction and must also be captured.
- Read-only evidence only; no production writes, grants, revokes, or candidate migrations.
