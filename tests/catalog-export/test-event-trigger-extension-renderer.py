#!/usr/bin/env python3
"""Positive and negative renderer coverage for extension and event-trigger fidelity."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

renderer = Path("scripts/kp2_catalog_ddl.py")
owner = {
    "kind": "role", "name": "kp_event_owner", "managed": False,
    "superuser": True, "inherit": False, "create_role": False,
    "create_database": False, "can_login": False, "replication": False,
    "bypass_rls": True, "connection_limit": -1, "settings": ["search_path=kp_event, public"],
}
function_owner = {
    "kind": "role", "name": "kp_event_function_owner", "managed": False,
    "superuser": False, "inherit": True, "create_role": False,
    "create_database": False, "can_login": False, "replication": False,
    "bypass_rls": False, "connection_limit": -1, "settings": [],
}
schema = {"kind": "schema", "name": "kp_event", "owner": "kp_event_owner", "acl": "{}"}
schema_comment = {
    "kind": "comment", "object_type": "schema", "name": "kp_event",
    "description": "event trigger fixture schema",
}
database_comment = {
    "kind": "comment", "object_type": "database", "name": "source_database_name",
    "description": "event trigger fixture database",
}
function = {
    "kind": "routine", "schema": "kp_event", "name": "ddl_hook",
    "identity_args": "", "return_type": "event_trigger", "routine_kind": "f",
    "owner": "kp_event_function_owner", "acl": "{}",
    "definition": (
        "CREATE OR REPLACE FUNCTION kp_event.ddl_hook() RETURNS event_trigger "
        "LANGUAGE plpgsql AS $$ BEGIN RETURN; END $$"
    ),
}
event = {
    "kind": "event_trigger", "name": "ddl_hook_start",
    "event": "ddl_command_start", "enabled": "O", "tags": ["CREATE TABLE", "ALTER TABLE"],
    "owner": "kp_event_owner", "function_schema": "kp_event",
    "function_name": "ddl_hook", "function_identity_args": "",
}

def event_dependency(event):
    return {
        "kind": "dependency", "object_type": "event trigger",
        "object_schema": None, "object_name": event["name"],
        "object_identity": event["name"], "object_sub_id": 0,
        "referenced_type": "function", "referenced_schema": event["function_schema"],
        "referenced_name": event["function_name"],
        "referenced_identity": f"function {event['function_schema']}.{event['function_name']}()",
        "referenced_sub_id": 0, "dependency_type": "n",
        "object_captured": True, "referenced_captured": True,
    }


def render_case(root, label, records, expected=0, tokens=(), include_event_dependency=True):
    records = list(records)
    if include_event_dependency:
        for event in [x for x in records if x.get("kind") == "event_trigger"]:
            records.append(event_dependency(event))
    source = root / (label + ".jsonl")
    output = root / (label + ".sql")
    source.write_text("".join(json.dumps(x) + "\n" for x in records))
    result = subprocess.run(
        [sys.executable, str(renderer), "--input", str(source), "--output", str(output)],
        text=True, capture_output=True,
    )
    if result.returncode != expected:
        raise AssertionError(f"{label}: expected rc={expected}, got {result.returncode}: {result.stderr}")
    if expected == 0:
        sql = output.read_text()
        for token in tokens:
            if token not in sql:
                raise AssertionError(f"{label}: missing SQL token {token!r}")
        return sql
    if output.exists():
        raise AssertionError(f"{label}: failed render left partial output")
    return result.stderr

with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    schema_privilege = {
        "kind": "privilege", "object_type": "schema", "schema": "kp_event",
        "object_name": "kp_event", "grantee": "PUBLIC", "grantor": "kp_event_owner",
        "privilege": "USAGE", "grantable": False,
    }
    sql = render_case(root, "event-trigger-positive",
        [owner, function_owner, schema, schema_comment, database_comment, function, event, schema_privilege], tokens=(
        'CREATE OR REPLACE FUNCTION kp_event.ddl_hook() RETURNS event_trigger',
        'COMMENT ON SCHEMA "kp_event" IS \'event trigger fixture schema\'',
        "COMMENT ON DATABASE %I IS %L",
        "current_database()",
        'CREATE EVENT TRIGGER \"ddl_hook_start\" ON ddl_command_start',
        "WHEN TAG IN (''ALTER TABLE'', ''CREATE TABLE'')",
        'EXECUTE FUNCTION \"kp_event\".\"ddl_hook\"()',
        'SET ROLE "kp_event_owner"',
        'ALTER ROLE "kp_event_owner" SET "search_path" TO \'kp_event, public\';',
        'GRANT USAGE ON SCHEMA "kp_event" TO PUBLIC',
    ))
    if sql.index('CREATE OR REPLACE FUNCTION') > sql.index('CREATE EVENT TRIGGER'):
        raise AssertionError("event trigger was emitted before its function")
    if sql.index('GRANT USAGE ON SCHEMA "kp_event" TO PUBLIC') > sql.index('CREATE EVENT TRIGGER'):
        raise AssertionError("event trigger was created before the remaining object ACLs")
    if not sql.startswith("-- Generated fail-closed DDL; review before execution.\nBEGIN;"):
        raise AssertionError("generated restore DDL is not transaction-wrapped")
    commit_marker = "\nCOMMIT;\n"
    commit_index = sql.rfind(commit_marker)
    if commit_index < 0:
        raise AssertionError("generated restore DDL has no final COMMIT")
    executable_after_commit = [
        line for line in sql[commit_index + len(commit_marker):].splitlines()
        if line.strip() and not line.lstrip().startswith("--")
    ]
    if executable_after_commit:
        raise AssertionError(f"generated restore DDL has executable statements after COMMIT: {executable_after_commit}")
    for token in ("CREATE EVENT TRIGGER", "ALTER EVENT TRIGGER"):
        if sql.find(token) > commit_index:
            raise AssertionError(f"{token} appears after COMMIT")
    for state, clause in (("D", "DISABLE"), ("R", "ENABLE REPLICA"), ("A", "ENABLE ALWAYS")):
        changed = dict(event, name="ddl_hook_" + state, enabled=state, tags=None)
        state_sql = render_case(root, "event-state-" + state, [owner, function_owner, schema, function, changed],
                                tokens=(f'ALTER EVENT TRIGGER "ddl_hook_{state}" {clause}',))
    render_case(root, "event-missing-function", [owner, schema, event], expected=2)
    render_case(root, "event-missing-dependency", [owner, function_owner, schema, function, event],
                expected=2, include_event_dependency=False)
    bad_return = dict(function, return_type="void")
    render_case(root, "event-wrong-return", [owner, function_owner, schema, bad_return, event], expected=2)
    bad_owner = dict(owner, superuser=False)
    render_case(root, "event-nonsuperuser-owner", [bad_owner, function_owner, schema, function, event], expected=2)
    bad_tags = dict(event, tags=["CREATE TABLE", "CREATE TABLE"])
    render_case(root, "event-duplicate-tags", [owner, function_owner, schema, function, bad_tags], expected=2)
    bad_event = dict(event, event="login")
    render_case(root, "event-unsupported-kind", [owner, function_owner, schema, function, bad_event], expected=2)
    bad_state = dict(event, enabled="X")
    render_case(root, "event-unsupported-state", [owner, function_owner, schema, function, bad_state], expected=2)
    bad_args = dict(event, function_identity_args="text")
    render_case(root, "event-function-with-arguments", [owner, function_owner, schema, function, bad_args], expected=2)
    duplicate_name = dict(event, event="sql_drop")
    render_case(root, "event-duplicate-name", [owner, function_owner, schema, function, event, duplicate_name], expected=2)

    extension_schema = dict(schema, name="extensions")
    extension = {
        "kind": "extension", "name": "pgcrypto", "version": "1.3",
        "schema": "extensions", "owner": "kp_event_owner", "relocatable": True,
    }
    extension_function = dict(
        function, schema="extensions", name="digest", identity_args="bytea, text", return_type="bytea", routine_kind="f",
        definition="CREATE OR REPLACE FUNCTION extensions.digest(bytea, text) RETURNS bytea LANGUAGE sql AS $ SELECT NULL::bytea $",
        owner="kp_event_owner",
    )
    extension_edge = {
        "kind": "dependency", "object_type": "function", "object_schema": "extensions",
        "object_name": "digest", "object_identity": "extensions.digest(pg_catalog.bytea,pg_catalog.text)",
        "object_sub_id": 0, "referenced_type": "extension", "referenced_schema": None,
        "referenced_name": "pgcrypto", "referenced_identity": "pgcrypto",
        "referenced_sub_id": 0, "dependency_type": "e",
        "object_captured": True, "referenced_captured": True,
    }
    ext_sql = render_case(root, "extension-positive",
        [owner, function_owner, extension_schema, extension, extension_function, extension_edge],
        tokens=('CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions" VERSION \'1.3\'',
                "extension pgcrypto", "SET ROLE \"kp_event_owner\""))
    if "CREATE OR REPLACE FUNCTION extensions.digest" in ext_sql:
        raise AssertionError("extension-owned function was independently recreated")
    extension_create = ext_sql.index('CREATE EXTENSION IF NOT EXISTS "pgcrypto"')
    extension_check = ext_sql.index('extension check pgcrypto')
    member_check = ext_sql.index('extension member extensions.digest')
    if not extension_create < extension_check < member_check:
        raise AssertionError(
            "extension creation and metadata verification must precede extension-member verification"
        )

    # Extension-owned tables, views and types are created by the extension
    # package. Their catalog records must be reconciled, not emitted twice.
    orioledb = dict(extension, name="orioledb", version="1.0")
    member_type = {
        "kind": "type", "schema": "extensions", "name": "member_label",
        "type_kind": "e", "definition": ["ready"], "owner": "kp_event_owner", "acl": "{}",
    }
    member_table = {
        "kind": "relation", "schema": "extensions", "name": "member_table",
        "relkind": "r", "access_method": "orioledb", "owner": "kp_event_owner",
        "is_partition": False, "rls_enabled": False, "rls_forced": False, "acl": "{}",
    }
    member_view = {
        "kind": "relation", "schema": "extensions", "name": "member_view",
        "relkind": "v", "view_definition": "SELECT 1 AS id",
        "owner": "kp_event_owner", "acl": "{}",
    }
    access_method = {
        "kind": "access_method", "name": "orioledb", "type": "t",
        "handler": "orioledb_tableam_handler()",
    }

    def extension_member_edge(family, name):
        return {
            "kind": "dependency", "object_type": family, "object_schema": "extensions",
            "object_name": name, "object_identity": f"extensions.{name}", "object_sub_id": 0,
            "referenced_type": "extension", "referenced_schema": None,
            "referenced_name": "orioledb", "referenced_identity": "orioledb",
            "referenced_sub_id": 0, "dependency_type": "e",
            "object_captured": True, "referenced_captured": True,
        }

    table_access_edge = {
        "kind": "dependency", "object_type": "table", "object_schema": "extensions",
        "object_name": "member_table", "object_identity": "extensions.member_table", "object_sub_id": 0,
        "referenced_type": "access method", "referenced_schema": None,
        "referenced_name": "orioledb", "referenced_identity": "orioledb",
        "referenced_sub_id": 0, "dependency_type": "n",
        "object_captured": True, "referenced_captured": True,
    }
    member_sql = render_case(root, "extension-members-and-access-method", [
        owner, extension_schema, orioledb, member_type, member_table, member_view, access_method,
        extension_member_edge("type", "member_label"),
        extension_member_edge("table", "member_table"),
        extension_member_edge("view", "member_view"),
        # A view's composite row type is created by the extension with the view.
        extension_member_edge("type", "member_view"),
        table_access_edge,
    ], tokens=("access method orioledb missing or differs from captured type/handler",))
    for duplicate_ddl in (
        'CREATE TYPE "extensions"."member_label"',
        'CREATE TABLE "extensions"."member_table"',
        'CREATE VIEW "extensions"."member_view"',
    ):
        if duplicate_ddl in member_sql:
            raise AssertionError(f"extension member was independently recreated: {duplicate_ddl}")


    # Extension-to-extension dependencies must order installation, not just
    # extension-owned routines. The prerequisite extension is emitted first.
    base_schema = dict(extension_schema, name="extensions_base")
    dependent_schema = dict(extension_schema, name="extensions_dependent")
    base_extension = dict(extension, name="base_ext", version="1.0", schema="extensions_base")
    dependent_extension = dict(extension, name="dependent_ext", version="1.0", schema="extensions_dependent")
    extension_order_edge = {
        "kind": "dependency", "object_type": "extension", "object_schema": None,
        "object_name": "dependent_ext", "object_identity": "dependent_ext", "object_sub_id": 0,
        "referenced_type": "extension", "referenced_schema": None,
        "referenced_name": "base_ext", "referenced_identity": "base_ext",
        "referenced_sub_id": 0, "dependency_type": "n",
        "object_captured": True, "referenced_captured": True,
    }
    ordered_extension_sql = render_case(root, "extension-to-extension-order", [
        owner, base_schema, dependent_schema, base_extension, dependent_extension,
        extension_order_edge,
    ])
    if ordered_extension_sql.index('CREATE EXTENSION IF NOT EXISTS "base_ext"') > ordered_extension_sql.index('CREATE EXTENSION IF NOT EXISTS "dependent_ext"'):
        raise AssertionError("dependent extension was installed before its prerequisite")
    bad_extension = dict(extension, owner="missing_owner")
    render_case(root, "extension-missing-owner",
        [owner, function_owner, extension_schema, bad_extension], expected=2)
    bad_version = dict(extension, version="")
    render_case(root, "extension-missing-version",
        [owner, function_owner, extension_schema, bad_version], expected=2)

print("event_trigger_function_dependency_owner_tags_and_enabled_state=passed")
print("extension_version_schema_owner_and_member_suppression=passed")
print("event_trigger_extension_negative_cases=passed")
