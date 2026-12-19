#!/usr/bin/env python3
"""Renderer tests for composite types, partitions, materialized views and identity sequences."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

renderer = Path("scripts/kp2_catalog_ddl.py")
role = {
    "kind": "role", "name": "kp_adv_owner", "managed": True,
    "superuser": False, "inherit": True, "create_role": False,
    "create_database": False, "can_login": False, "replication": False,
    "bypass_rls": False, "connection_limit": -1, "settings": [],
}
reader_role = {
    "kind": "role", "name": "kp_adv_reader", "managed": True,
    "superuser": False, "inherit": True, "create_role": False,
    "create_database": False, "can_login": False, "replication": False,
    "bypass_rls": False, "connection_limit": -1, "settings": [],
}
base = [
    role,
    reader_role,
    {"kind": "schema", "name": "kp_adv", "owner": "kp_adv_owner", "acl": "{}"},
    {"kind": "privilege", "object_type": "schema", "schema": "kp_adv", "object_name": "kp_adv",
     "grantee": "kp_adv_reader", "grantor": "kp_adv_owner", "privilege": "USAGE", "grantable": False},
    {"kind": "access_method", "name": "heap", "type": "t", "handler": "heap_tableam_handler(internal)"},
    {"kind": "type", "schema": "kp_adv", "name": "job_label", "owner": "kp_adv_owner",
     "type_kind": "c", "acl": "{}",
     "definition": [{"name": "code", "type": "text", "collation": None},
                    {"name": "priority", "type": "integer", "collation": None}]},
    {"kind": "relation", "schema": "kp_adv", "name": "events", "owner": "kp_adv_owner",
     "relkind": "p", "access_method": None, "is_partition": False,
     "partition_key": "RANGE (occurred_on)", "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "events", "ordinal": 1,
     "name": "event_id", "type": "bigint", "not_null": True, "default": None, "identity": "", "generated": "", "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "events", "ordinal": 2,
     "name": "occurred_on", "type": "date", "not_null": True, "default": None, "identity": "", "generated": "", "acl": "{}"},
    {"kind": "relation", "schema": "kp_adv", "name": "events_2026", "owner": "kp_adv_owner",
     "relkind": "r", "access_method": "heap", "is_partition": True,
     "partition_parent": {"schema": "kp_adv", "name": "events"},
     "partition_bound": "FOR VALUES FROM ('2026-01-01') TO ('2027-01-01')",
     "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "relation", "schema": "kp_adv", "name": "event_counts", "owner": "kp_adv_owner",
     "relkind": "m", "access_method": "heap",
     "view_definition": " SELECT count(*) AS total FROM kp_adv.events;",
     "materialized_view_populated": True, "acl": "{}"},
    {"kind": "relation", "schema": "kp_adv", "name": "event_view", "owner": "kp_adv_owner",
     "relkind": "v", "view_definition": " SELECT event_id FROM kp_adv.events",
     "acl": "{}"},
    {"kind": "dependency", "object_type": "materialized view", "object_schema": "kp_adv",
     "object_name": "event_counts", "object_identity": "kp_adv.event_counts", "object_sub_id": 0,
     "referenced_type": "table", "referenced_schema": "kp_adv", "referenced_name": "events",
     "referenced_identity": "kp_adv.events", "referenced_sub_id": 0, "dependency_type": "n",
     "object_captured": True, "referenced_captured": True},
    {"kind": "dependency", "object_type": "view", "object_schema": "kp_adv",
     "object_name": "event_view", "object_identity": "kp_adv.event_view", "object_sub_id": 0,
     "referenced_type": "table", "referenced_schema": "kp_adv", "referenced_name": "events",
     "referenced_identity": "kp_adv.events", "referenced_sub_id": 0, "dependency_type": "n",
     "object_captured": True, "referenced_captured": True},
    {"kind": "relation", "schema": "kp_adv", "name": "owners", "owner": "kp_adv_owner",
     "relkind": "r", "access_method": "heap", "is_partition": False,
     "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "owners", "ordinal": 1,
     "name": "id", "type": "bigint", "not_null": True, "default": None,
     "identity": "d", "generated": "", "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "owners", "ordinal": 2,
     "name": "label", "type": "text", "not_null": True, "default": None,
     "identity": "", "generated": "", "acl": "{}"},
    {"kind": "sequence", "schema": "kp_adv", "name": "owners_id_seq", "owner": "kp_adv_owner",
     "data_type": "bigint", "start": 1, "increment": 1, "min": 1,
     "max": 9223372036854775807, "cache": 1, "cycle": False,
     "owned_by": {"schema": "kp_adv", "table": "owners", "column": "id", "dependency_type": "i"}, "acl": "{}"},
    {"kind": "relation", "schema": "kp_adv", "name": "audit", "owner": "kp_adv_owner",
     "relkind": "r", "access_method": "heap", "is_partition": False,
     "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "audit", "ordinal": 1,
     "name": "id", "type": "bigint", "not_null": True,
     "default": "nextval('kp_adv.audit_seq'::regclass)", "identity": "", "generated": "", "acl": "{}"},
    {"kind": "sequence", "schema": "kp_adv", "name": "audit_seq", "owner": "kp_adv_owner",
     "data_type": "bigint", "start": 1, "increment": 1, "min": 1,
     "max": 9223372036854775807, "cache": 1, "cycle": False,
     "owned_by": {"schema": "kp_adv", "table": "audit", "column": "id", "dependency_type": "a"}, "acl": "{}"},
    {"kind": "dependency", "object_type": "table column", "object_schema": "kp_adv",
     "object_name": "audit", "object_identity": "kp_adv.audit.id", "object_sub_id": 1,
     "referenced_type": "sequence", "referenced_schema": "kp_adv", "referenced_name": "audit_seq",
     "referenced_identity": "kp_adv.audit_seq", "referenced_sub_id": 0,
     "dependency_type": "n", "dependency_source": "column_default",
     "object_captured": True, "referenced_captured": True},
    {"kind": "relation", "schema": "kp_adv", "name": "generated_values", "owner": "kp_adv_owner",
     "relkind": "r", "access_method": "heap", "is_partition": False,
     "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "generated_values", "ordinal": 1,
     "name": "base", "type": "integer", "not_null": False, "default": None,
     "identity": "", "generated": "", "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "generated_values", "ordinal": 2,
     "name": "doubled", "type": "integer", "not_null": False, "default": "base * 2",
     "identity": "", "generated": "s", "acl": "{}"},
]
# A domain default can depend on a user function. The emitted DDL must
# follow the catalog DAG, even though domain types normally have an earlier
# fallback family phase than routines.
base.extend([
    {"kind": "routine", "schema": "kp_adv", "name": "domain_default", "identity_args": "",
     "return_type": "text", "routine_kind": "f",
     "definition": "CREATE OR REPLACE FUNCTION kp_adv.domain_default() RETURNS text LANGUAGE sql IMMUTABLE AS $kp$ SELECT 'domain-default'::text $kp$",
     "owner": "kp_adv_owner", "acl": "{}"},
    {"kind": "type", "schema": "kp_adv", "name": "defaulted_label", "owner": "kp_adv_owner",
     "type_kind": "d", "definition": {"base": "text", "default": "kp_adv.domain_default()",
     "not_null": False, "domain_constraints": []}, "acl": "{}"},
    {"kind": "dependency", "object_type": "type", "object_schema": "kp_adv",
     "object_name": "defaulted_label", "object_identity": "kp_adv.defaulted_label", "object_sub_id": 0,
     "referenced_type": "function", "referenced_schema": "kp_adv", "referenced_name": "domain_default",
     "referenced_identity": "kp_adv.domain_default()", "referenced_sub_id": 0,
     "dependency_type": "n", "object_captured": True, "referenced_captured": True},
])
# A foreign key's referenced unique/primary-key index is a prerequisite.
# The renderer must map that index identity back to its atomic constraint DDL.
base.extend([
    {"kind": "relation", "schema": "kp_adv", "name": "jobs", "owner": "kp_adv_owner",
     "relkind": "r", "access_method": "heap", "is_partition": False,
     "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "jobs", "ordinal": 1,
     "name": "id", "type": "bigint", "not_null": True, "default": None, "identity": "", "generated": "", "acl": "{}"},
    {"kind": "column", "schema": "kp_adv", "relation": "jobs", "ordinal": 2,
     "name": "owner_id", "type": "bigint", "not_null": True, "default": None, "identity": "", "generated": "", "acl": "{}"},
    {"kind": "constraint", "schema": "kp_adv", "relation": "owners", "name": "owners_pkey",
     "type": "p", "definition": "PRIMARY KEY (id)", "validated": True},
    {"kind": "constraint", "schema": "kp_adv", "relation": "jobs", "name": "jobs_owner_id_fkey",
     "type": "f", "definition": "FOREIGN KEY (owner_id) REFERENCES kp_adv.owners(id)", "validated": True},
    {"kind": "column", "schema": "kp_adv", "relation": "jobs", "ordinal": 3,
     "name": "quantity", "type": "kp_adv.defaulted_label", "not_null": False,
     "default": None, "identity": "", "generated": "", "acl": "{}"},
    {"kind": "relation", "schema": "kp_adv", "name": "jobs_view", "owner": "kp_adv_owner",
     "relkind": "v", "view_definition": " SELECT id FROM kp_adv.jobs", "acl": "{}"},
    {"kind": "dependency", "object_type": "table column", "object_schema": "kp_adv",
     "object_name": "jobs", "object_identity": "kp_adv.jobs.quantity", "object_sub_id": 3,
     "referenced_type": "type", "referenced_schema": "kp_adv", "referenced_name": "defaulted_label",
     "referenced_identity": "kp_adv.defaulted_label", "referenced_sub_id": 0,
     "dependency_type": "n", "object_captured": True, "referenced_captured": True},
    {"kind": "dependency", "object_type": "view", "object_schema": "kp_adv",
     "object_name": "jobs_view", "object_identity": "kp_adv.jobs_view", "object_sub_id": 0,
     "referenced_type": "table column", "referenced_schema": "kp_adv", "referenced_name": "jobs",
     "referenced_identity": "kp_adv.jobs.id", "referenced_sub_id": 1,
     "dependency_type": "n", "object_captured": True, "referenced_captured": True},
    {"kind": "constraint", "schema": "kp_adv", "relation": "jobs", "name": "jobs_pkey",
     "type": "p", "definition": "PRIMARY KEY (id)", "validated": True},
    {"kind": "dependency", "object_type": "table constraint", "object_schema": "kp_adv",
     "object_name": None, "object_identity": "jobs_pkey on kp_adv.jobs", "object_sub_id": 0,
     "referenced_type": "table column", "referenced_schema": "kp_adv", "referenced_name": "jobs",
     "referenced_identity": "kp_adv.jobs.id", "referenced_sub_id": 1,
     "dependency_type": "a", "object_captured": True, "referenced_captured": True},
    {"kind": "index", "schema": "kp_adv", "table": "jobs", "name": "jobs_idx",
     "definition": "CREATE INDEX jobs_idx ON kp_adv.jobs USING btree (id)", "valid": True, "ready": True},
    {"kind": "dependency", "object_type": "index", "object_schema": "kp_adv",
     "object_name": "jobs_idx", "object_identity": "kp_adv.jobs_idx", "object_sub_id": 0,
     "referenced_type": "table column", "referenced_schema": "kp_adv", "referenced_name": "jobs",
     "referenced_identity": "kp_adv.jobs.id", "referenced_sub_id": 1,
     "dependency_type": "a", "object_captured": True, "referenced_captured": True},
    {"kind": "dependency", "object_type": "table constraint", "object_schema": "kp_adv",
     "object_name": None, "object_identity": "jobs_owner_id_fkey on kp_adv.jobs", "object_sub_id": 0,
     "referenced_type": "index", "referenced_schema": "kp_adv", "referenced_name": "owners_pk_idx",
     "referenced_identity": "kp_adv.owners_pk_idx", "referenced_sub_id": 0,
     "dependency_type": "n", "object_captured": True, "referenced_captured": True},
    {"kind": "dependency", "object_type": "index", "object_schema": "kp_adv",
     "object_name": "owners_pk_idx", "object_identity": "kp_adv.owners_pk_idx", "object_sub_id": 0,
     "referenced_type": "table constraint", "referenced_schema": "kp_adv", "referenced_name": "owners_pkey",
     "referenced_identity": "owners_pkey on kp_adv.owners", "referenced_sub_id": 0,
     "dependency_type": "i", "object_captured": True, "referenced_captured": True},
])

def run_case(root, name, records, expected=0):
    source, output = root / (name + ".jsonl"), root / (name + ".sql")
    source.write_text("".join(json.dumps(x) + "\n" for x in records))
    result = subprocess.run([sys.executable, str(renderer), "--input", str(source),
                             "--output", str(output)], text=True, capture_output=True)
    if result.returncode != expected:
        generated = output.read_text() if output.exists() else ""
        raise AssertionError(
            f"{name}: expected rc={expected}, got {result.returncode}: "
            f"stderr={result.stderr!r}, records={json.dumps(records, sort_keys=True)!r}, "
            f"generated={generated!r}"
        )
    if expected:
        if output.exists():
            raise AssertionError(f"{name}: refusal left partial DDL")
        return result.stderr
    return output.read_text()

with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    sql = run_case(root, "advanced-positive", base)
    required = [
        'CREATE TYPE "kp_adv"."job_label" AS ("code" text, "priority" integer)',
        'PARTITION BY RANGE (occurred_on)',
        'PARTITION OF "kp_adv"."events" FOR VALUES FROM',
        'CREATE MATERIALIZED VIEW "kp_adv"."event_counts" USING "heap"',
        'WITH DATA',
        'GENERATED BY DEFAULT AS IDENTITY (START WITH 1 INCREMENT BY 1',
        "pg_get_serial_sequence",
        'CREATE SEQUENCE "kp_adv"."audit_seq"',
        'OWNED BY "kp_adv"."audit"."id"',
        'GENERATED ALWAYS AS (base * 2) STORED',
        "FROM pg_am am WHERE am.amname='heap'",
        "actual_type IS DISTINCT FROM 't'",
        "actual_handler IS DISTINCT FROM 'heap_tableam_handler(internal)'",
    ]
    for token in required:
        if token not in sql:
            raise AssertionError(f"advanced renderer output missing {token!r}")
    if sql.index("CREATE OR REPLACE FUNCTION kp_adv.domain_default()") > sql.index('CREATE DOMAIN "kp_adv"."defaulted_label"'):
        raise AssertionError("domain was emitted before its function prerequisite")
    if 'CREATE SEQUENCE "kp_adv"."owners_id_seq"' in sql:
        raise AssertionError("identity-owned sequence was independently created")
    parent_ddl = 'CREATE TABLE "kp_adv"."events"'
    partition_ddl = 'CREATE TABLE "kp_adv"."events_2026" PARTITION OF'
    view_ddl = 'CREATE VIEW "kp_adv"."event_view"'
    matview_ddl = 'CREATE MATERIALIZED VIEW "kp_adv"."event_counts"'
    if sql.index(parent_ddl) > sql.index(view_ddl):
        raise AssertionError("view was emitted before its referenced table")
    if sql.index(parent_ddl) > sql.index(matview_ddl):
        raise AssertionError("materialized view was emitted before its referenced table")
    if sql.index(parent_ddl) > sql.index(partition_ddl):
        raise AssertionError("partition statement scheduler emitted child before its parent")
    partition_method_set = "SET default_table_access_method = 'heap'"
    partition_method_reset = "RESET default_table_access_method"
    if not (sql.index(partition_method_set) < sql.index(partition_ddl) < sql.index(partition_method_reset)):
        raise AssertionError("partition restore did not pin and restore the captured table access method")
    jobs_ddl = 'CREATE TABLE "kp_adv"."jobs"'
    domain_ddl = 'CREATE DOMAIN "kp_adv"."defaulted_label"'
    jobs_view_ddl = 'CREATE VIEW "kp_adv"."jobs_view"'
    if sql.index(domain_ddl) > sql.index(jobs_ddl):
        raise AssertionError("domain type was emitted after a table that uses it")
    schema_usage = 'GRANT USAGE ON SCHEMA "kp_adv" TO "kp_adv_reader" GRANTED BY "kp_adv_owner"'
    if sql.index(schema_usage) > sql.index(jobs_ddl):
        raise AssertionError("schema USAGE prerequisite was granted after dependent table DDL")
    if sql.index(jobs_ddl) > sql.index(jobs_view_ddl):
        raise AssertionError(
            "view was emitted before atomic table DDL completed all column prerequisites"
        )
    jobs_pk_ddl = 'ADD CONSTRAINT "jobs_pkey" PRIMARY KEY (id)'
    jobs_idx_ddl = 'CREATE INDEX jobs_idx ON kp_adv.jobs USING btree (id)'
    audit_seq_ddl = 'CREATE SEQUENCE "kp_adv"."audit_seq"'
    audit_table_ddl = 'CREATE TABLE "kp_adv"."audit"'
    audit_owned_by_ddl = 'ALTER SEQUENCE "kp_adv"."audit_seq" OWNED BY "kp_adv"."audit"."id"'
    if sql.index(audit_seq_ddl) > sql.index(audit_table_ddl):
        raise AssertionError("serial sequence was emitted after its table default references it")
    if sql.index(audit_table_ddl) > sql.index(audit_owned_by_ddl):
        raise AssertionError("serial sequence ownership was emitted before its table exists")
    if sql.index(jobs_ddl) > sql.index(jobs_pk_ddl):
        raise AssertionError("primary-key ALTER TABLE was emitted before its owning table")
    if sql.index(jobs_ddl) > sql.index(jobs_idx_ddl):
        raise AssertionError("index was emitted before its owning table")
    pk_index = sql.index('ADD CONSTRAINT "owners_pkey"')
    fk_index = sql.index('ADD CONSTRAINT "jobs_owner_id_fkey"')
    if pk_index > fk_index:
        raise AssertionError(
            f"foreign key was emitted before its referenced primary-key index: "
            f"pk_index={pk_index} fk_index={fk_index}\\n{sql}"
        )

    bad = [dict(x) for x in base]
    bad = [x for x in base if not (x.get("kind") == "relation" and x.get("name") == "events_2026")]
    partition_record = next(x for x in base if x.get("kind") == "relation" and x.get("name") == "events_2026")
    bad.append(dict(partition_record, partition_parent=None))
    run_case(root, "partition-missing-parent", bad, expected=2)
    bad = [x for x in base if not (x.get("kind") == "sequence" and x.get("name") == "owners_id_seq")]
    run_case(root, "identity-missing-sequence", bad, expected=2)
    bad = [dict(x) for x in base]
    bad = [dict(x, definition=None) if x.get("kind") == "type" and x.get("type_kind") == "c" else x for x in bad]
    run_case(root, "composite-missing-attributes", bad, expected=2)
    bad = [dict(x) for x in base]
    bad = [dict(x, materialized_view_populated=None) if x.get("kind") == "relation" and x.get("relkind") == "m" else x for x in bad]
    run_case(root, "materialized-view-missing-state", bad, expected=2)
    bad = [dict(x) for x in base]
    bad = [dict(x, default=None) if x.get("kind") == "column" and x.get("name") == "doubled" else x for x in bad]
    run_case(root, "generated-column-missing-expression", bad, expected=2)
    bad = [dict(x) for x in base]
    bad = [dict(x, generated="v") if x.get("kind") == "column" and x.get("name") == "doubled" else x for x in bad]
    run_case(root, "generated-column-unsupported-mode", bad, expected=2)
    bad = [dict(x, type="x") if x.get("kind") == "access_method" else dict(x) for x in base]
    run_case(root, "access-method-unsupported-type", bad, expected=2)

print("composite_partition_materialized_view_identity_sequence_generated_column_rendering=passed")
print("partition_identity_composite_materialized_negative_cases=passed")
