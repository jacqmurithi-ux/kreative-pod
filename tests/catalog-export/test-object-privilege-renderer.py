#!/usr/bin/env python3
"""Positive and negative tests for grantor-preserving PostgreSQL object ACL DDL."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

renderer = Path("scripts/kp2_catalog_ddl.py")
role = lambda name, superuser=False: {
    "kind": "role", "name": name, "managed": False, "superuser": superuser,
    "inherit": True, "create_role": False, "create_database": False,
    "can_login": False, "replication": False, "bypass_rls": False,
    "connection_limit": -1, "settings": [],
}
roles = [role("kp_acl_owner"), role("kp_acl_reader"), role("kp_acl_grantor", True)]
base = [
    *roles,
    {"kind": "access_method", "name": "heap", "type": "t", "handler": "heap_tableam_handler(internal)"},
    {"kind": "parameter_acl", "parameter": "plan_filter.filter_select_only",
     "grantee": "kp_acl_reader", "grantor": "kp_acl_grantor", "privilege": "SET", "grantable": True},
    {"kind": "parameter_acl", "parameter": "plan_filter.statement_cost_limit",
     "grantee": "kp_acl_reader", "grantor": "kp_acl_grantor", "privilege": "ALTER SYSTEM", "grantable": False},
    {"kind": "schema", "name": "kp_acl", "owner": "kp_acl_owner", "acl": "{}"},
    {"kind": "type", "schema": "kp_acl", "name": "status", "owner": "kp_acl_owner",
     "type_kind": "e", "definition": ["ready", "done"], "acl": "{}"},
    {"kind": "sequence", "schema": "kp_acl", "name": "items_seq", "owner": "kp_acl_owner",
     "data_type": "bigint", "start": 1, "increment": 1, "min": 1,
     "max": 9223372036854775807, "cache": 1, "cycle": False, "acl": "{}"},
    {"kind": "relation", "schema": "kp_acl", "name": "items", "owner": "kp_acl_owner",
     "relkind": "r", "access_method": "heap", "rls_enabled": False, "rls_forced": False, "acl": "{}"},
    {"kind": "column", "schema": "kp_acl", "relation": "items", "ordinal": 1,
     "name": "qty", "type": "integer", "not_null": False, "default": None, "acl": "{}"},
    {"kind": "routine", "schema": "kp_acl", "name": "get_qty", "identity_args": "",
     "owner": "kp_acl_owner", "acl": "{}",
     "definition": "CREATE OR REPLACE FUNCTION kp_acl.get_qty() RETURNS integer LANGUAGE sql AS $$ SELECT 1 $$"},
]
privileges = [
    {"kind": "privilege", "object_type": "schema", "schema": "kp_acl", "object_name": "kp_acl",
     "grantee": "kp_acl_reader", "grantor": "kp_acl_grantor", "privilege": "USAGE", "grantable": False},
    {"kind": "privilege", "object_type": "relation", "schema": "kp_acl", "object_name": "items",
     "grantee": "kp_acl_reader", "grantor": "kp_acl_owner", "privilege": "SELECT", "grantable": True},
    {"kind": "privilege", "object_type": "sequence", "schema": "kp_acl", "object_name": "items_seq",
     "grantee": "kp_acl_reader", "grantor": "kp_acl_owner", "privilege": "USAGE", "grantable": False},
    {"kind": "privilege", "object_type": "column", "schema": "kp_acl", "object_name": "items",
     "subobject": "qty", "grantee": "kp_acl_reader", "grantor": "kp_acl_owner",
     "privilege": "UPDATE", "grantable": False},
    {"kind": "privilege", "object_type": "type", "schema": "kp_acl", "object_name": "status",
     "grantee": "PUBLIC", "grantor": "kp_acl_owner", "privilege": "USAGE", "grantable": False},
    {"kind": "privilege", "object_type": "routine", "schema": "kp_acl", "object_name": "get_qty",
     "subobject": "", "grantee": "kp_acl_reader", "grantor": "kp_acl_owner",
     "privilege": "EXECUTE", "grantable": False},
]

def render(root, name, records, expected=0):
    source, output = root / (name + ".jsonl"), root / (name + ".sql")
    source.write_text("".join(json.dumps(x) + "\n" for x in records))
    result = subprocess.run([sys.executable, str(renderer), "--input", str(source),
                             "--output", str(output)], text=True, capture_output=True)
    if result.returncode != expected:
        raise AssertionError(f"{name}: expected rc={expected}, got {result.returncode}: {result.stderr}")
    if expected:
        if output.exists():
            raise AssertionError(f"{name}: refused DDL left partial output")
        return result.stderr
    return output.read_text()

with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    sql = render(root, "object-acl-positive", base + privileges)
    expected = [
        'SET ROLE "kp_acl_grantor";',
        'GRANT USAGE ON SCHEMA "kp_acl" TO "kp_acl_reader" GRANTED BY "kp_acl_grantor";',
        'GRANT SELECT ON TABLE "kp_acl"."items" TO "kp_acl_reader" WITH GRANT OPTION GRANTED BY "kp_acl_owner";',
        'GRANT USAGE ON SEQUENCE "kp_acl"."items_seq" TO "kp_acl_reader" GRANTED BY "kp_acl_owner";',
        'GRANT UPDATE ("qty") ON TABLE "kp_acl"."items" TO "kp_acl_reader" GRANTED BY "kp_acl_owner";',
        'GRANT USAGE ON TYPE "kp_acl"."status" TO PUBLIC GRANTED BY "kp_acl_owner";',
        'GRANT EXECUTE ON ROUTINE "kp_acl"."get_qty"() TO "kp_acl_reader" GRANTED BY "kp_acl_owner";',
        'GRANT SET ON PARAMETER "plan_filter"."filter_select_only" TO "kp_acl_reader" WITH GRANT OPTION GRANTED BY "kp_acl_grantor";',
        'GRANT ALTER SYSTEM ON PARAMETER "plan_filter"."statement_cost_limit" TO "kp_acl_reader" GRANTED BY "kp_acl_grantor";',
    ]
    for token in expected:
        if token not in sql:
            raise AssertionError(f"missing grantor-aware ACL statement: {token}")
    if r"\nGRANT" in sql:
        raise AssertionError("grantor-scoped ACL wrapper emitted literal backslash-n")

    bad = dict(privileges[1], privilege="CREATE")
    render(root, "acl-invalid-privilege", base + [bad], expected=2)
    bad = dict(privileges[1], grantor="missing_grantor")
    render(root, "acl-unclassified-grantor", base + [bad], expected=2)
    bad = dict(privileges[1], object_type="unknown")
    render(root, "acl-unknown-object-family", base + [bad], expected=2)

    parameter_records = [x for x in base if x.get("kind") == "parameter_acl"]
    without_parameter_records = [x for x in base if x.get("kind") != "parameter_acl"]
    bad_parameter = dict(parameter_records[0], grantor="missing_grantor")
    render(root, "parameter-acl-unclassified-grantor",
           without_parameter_records + [bad_parameter], expected=2)
    bad_parameter = dict(parameter_records[0], privilege="CREATE")
    render(root, "parameter-acl-unsupported-privilege",
           without_parameter_records + [bad_parameter], expected=2)
    bad_parameter = dict(parameter_records[0], grantee="PUBLIC", grantable=True)
    render(root, "parameter-acl-public-grant-option",
           without_parameter_records + [bad_parameter], expected=2)

print("object_acl_exact_grantor_and_grant_option_rendering=passed")
print("schema_table_column_sequence_type_routine_acl_rendering=passed")
print("object_acl_negative_cases=passed")
