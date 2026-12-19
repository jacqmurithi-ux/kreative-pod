#!/usr/bin/env python3
"""Fail-closed, dependency-ordered PostgreSQL DDL renderer.

This renderer intentionally supports a narrow object set. It refuses to emit
partial DDL when it sees an object family or privilege state it cannot preserve.
It never connects to a database and never emits role credentials.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

from kp2_dependency_contract import DependencyContractError, topological_order, validate_dependencies

SUPPORTED_KINDS = {
    "schema", "type", "sequence", "relation", "column", "constraint",
    "index", "routine", "trigger", "policy", "role", "role_membership",
    "database_acl", "default_acl", "parameter_acl", "comment", "privilege", "dependency", "extension", "access_method", "event_trigger", "event_trigger_inventory", "snapshot_manifest", "unsupported_catalog",
}
RELKINDS = {"r": "table", "p": "partitioned table", "v": "view"}
ORDER = {"schema": 0, "type": 1, "sequence": 2, "relation": 3,
         "column": 4, "constraint": 5, "index": 6, "routine": 7,
         "policy": 8, "trigger": 9}


class UnsupportedCatalog(RuntimeError):
    pass


def ident(value: str) -> str:
    if not isinstance(value, str) or not value:
        raise UnsupportedCatalog(f"invalid empty/non-string SQL identifier: {value!r}")
    return '"' + value.replace('"', '""') + '"'


def qname(schema: str, name: str) -> str:
    return ident(schema) + "." + ident(name)


def literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def load_snapshot(path: Path) -> list[dict]:
    records = []
    for line_no, line in enumerate(path.read_text().splitlines(), 1):
        try:
            item = json.loads(line)
        except Exception as exc:
            raise UnsupportedCatalog(f"invalid JSONL at line {line_no}: {exc}") from exc
        if not isinstance(item, dict) or not isinstance(item.get("kind"), str):
            raise UnsupportedCatalog(f"line {line_no}: catalog record has no kind")
        records.append(item)
    if not records:
        raise UnsupportedCatalog("empty catalog snapshot")
    return records


def require_default_acl(item: dict, label: str) -> None:
    acl = item.get("acl")
    # NULL/default ACLs are represented by '{}' in this snapshotter. Any
    # explicit ACL is rejected until grantor/grantee semantics are reconstructed.
    if acl not in (None, "{}", []):
        raise UnsupportedCatalog(f"{label}: explicit ACL is not yet reconstructable")


def render(records: list[dict]) -> str:
    by_kind: dict[str, list[dict]] = defaultdict(list)
    try:
        dependency_plan = validate_dependencies(records)
    except DependencyContractError as exc:
        raise UnsupportedCatalog(str(exc)) from exc
    for item in records:
        kind = item["kind"]
        if kind not in SUPPORTED_KINDS:
            raise UnsupportedCatalog(f"unsupported catalog kind '{kind}'")
        # Role ownership is not applicable to role records. Object ownership
        # remains fail-closed until the dedicated ownership renderer is added.
        if kind not in ("role", "role_membership", "database_acl", "default_acl", "parameter_acl", "schema", "type", "sequence", "relation", "routine", "extension", "access_method", "event_trigger") and "owner" in item and item["owner"] is not None:
            raise UnsupportedCatalog(
                f"{kind} {item.get('schema', '')}.{item.get('name', '')}: "
                "explicit ownership is not yet reconstructable"
            )
        by_kind[kind].append(item)

    # The snapshotter inventories known-but-unimplemented PostgreSQL object
    # families explicitly. Refuse before emitting SQL, with precise identity.
    for unsupported in by_kind["unsupported_catalog"]:
        family = unsupported.get("family")
        identity = unsupported.get("identity")
        reason = unsupported.get("reason")
        if not all(isinstance(value, str) and value for value in (family, identity, reason)):
            raise UnsupportedCatalog("unsupported catalog inventory record is incomplete")
        raise UnsupportedCatalog(
            f"unsupported catalog family {family!r} at {identity!r}: {reason}"
        )

    if len(by_kind["snapshot_manifest"]) > 1:
        raise UnsupportedCatalog("snapshot manifest is duplicated")
    if by_kind["snapshot_manifest"]:
        manifest = by_kind["snapshot_manifest"][0]
        complete = manifest.get("complete_families")
        if manifest.get("format_version") != 1 or not isinstance(complete, list):
            raise UnsupportedCatalog("snapshot manifest is incomplete or unsupported")
        scope = manifest.get("scope")
        if scope not in (None, "full_catalog"):
            raise UnsupportedCatalog(f"snapshot manifest has unsupported scope {scope!r}")
        if scope == "full_catalog":
            if len(by_kind["event_trigger_inventory"]) != 1:
                raise UnsupportedCatalog(
                    "full catalog snapshot manifest requires an event-trigger inventory marker"
                )
            required_families = {
                "schema", "relation", "column", "constraint", "index", "routine",
                "trigger", "policy", "extension", "type", "sequence", "role",
                "role_membership", "privilege", "default_acl", "database_acl", "parameter_acl", "comment",
                "event_trigger", "dependency", "unsupported_catalog", "access_method",
            }
            if not required_families.issubset(set(complete)):
                missing = sorted(required_families - set(complete))
                raise UnsupportedCatalog(f"snapshot manifest omits required catalog families: {missing!r}")

    if len(by_kind["event_trigger_inventory"]) > 1:
        raise UnsupportedCatalog("event-trigger inventory manifest is duplicated")
    if by_kind["event_trigger_inventory"]:
        inventory = by_kind["event_trigger_inventory"][0]
        if inventory.get("complete") is not True or type(inventory.get("count")) is not int:
            raise UnsupportedCatalog("event-trigger inventory manifest is incomplete")
        if inventory["count"] != len(by_kind["event_trigger"]):
            raise UnsupportedCatalog(
                "event-trigger inventory count mismatch: captured count does not match event-trigger records"
            )

    statements: list[str] = []
    role_names = set()
    for role in sorted(by_kind["role"], key=lambda x: x.get("name", "")):
        name = role.get("name")
        if not isinstance(name, str) or not name or name in role_names:
            raise UnsupportedCatalog("role record has missing or duplicate name")
        role_names.add(name)
        fields = ("superuser", "inherit", "create_role", "create_database",
                  "can_login", "replication", "bypass_rls", "connection_limit")
        if any(field not in role for field in fields):
            raise UnsupportedCatalog(f"role {name}: incomplete role attributes")
        boolean_fields = fields[:-1]
        if any(type(role[field]) is not bool for field in boolean_fields):
            raise UnsupportedCatalog(f"role {name}: role boolean attributes must be JSON booleans")
        if type(role["connection_limit"]) is not int:
            raise UnsupportedCatalog(f"role {name}: connection_limit must be an integer")
        settings = role.get("settings", [])
        if not isinstance(settings, list) or any(not isinstance(x, str) or "=" not in x for x in settings):
            raise UnsupportedCatalog(f"role {name}: settings must be key=value strings")
        setting_names = set()
        parsed_settings = []
        for setting in settings:
            parameter, value = setting.split("=", 1)
            if not parameter or parameter in setting_names:
                raise UnsupportedCatalog(f"role {name}: empty or duplicate setting name")
            setting_names.add(parameter)
            parsed_settings.append((parameter, value))
        attrs = [
            "SUPERUSER" if role["superuser"] else "NOSUPERUSER",
            "INHERIT" if role["inherit"] else "NOINHERIT",
            "CREATEROLE" if role["create_role"] else "NOCREATEROLE",
            "CREATEDB" if role["create_database"] else "NOCREATEDB",
            "LOGIN" if role["can_login"] else "NOLOGIN",
            "REPLICATION" if role["replication"] else "NOREPLICATION",
            "BYPASSRLS" if role["bypass_rls"] else "NOBYPASSRLS",
            f"CONNECTION LIMIT {int(role['connection_limit'])}",
        ]
        if role.get("managed") not in (True, False):
            raise UnsupportedCatalog(f"role {name}: explicit managed classification is required")
        checks = " AND ".join(
            f"{column} = {str(value).lower()}"
            for column, value in (
                ("rolsuper", role["superuser"]),
                ("rolinherit", role["inherit"]),
                ("rolcreaterole", role["create_role"]),
                ("rolcreatedb", role["create_database"]),
                ("rolcanlogin", role["can_login"]),
                ("rolreplication", role["replication"]),
                ("rolbypassrls", role["bypass_rls"]),
                ("rolconnlimit", int(role["connection_limit"])),
            )
        )
        if role["managed"] is True:
            create_role = f"CREATE ROLE {ident(name)} WITH " + " ".join(attrs)
            statements.append(
                "DO $kp2managedrole$ BEGIN "
                f"IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname={literal(name)}) THEN "
                f"EXECUTE {literal(create_role)}; "
                f"ELSIF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname={literal(name)} AND {checks}) THEN "
                f"RAISE EXCEPTION 'managed role % exists with different attributes', {literal(name)}; "
                "END IF; END $kp2managedrole$;"
            )
        else:
            statements.append(
                f"DO $kp2$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles "
                f"WHERE rolname = {literal(name)} AND {checks}) THEN "
                f"RAISE EXCEPTION 'pre-existing role % missing or attributes differ', "
                f"{literal(name)}; END IF; END $kp2$;"
            )
        for parameter, value in parsed_settings:
            statements.append(
                f"ALTER ROLE {ident(name)} SET {ident(parameter)} TO {literal(value)};"
            )

    role_by_name = {role["name"]: role for role in by_kind["role"]}

    def append_owned(sql: str, owner: str, label: str) -> None:
        if not isinstance(owner, str) or not owner:
            raise UnsupportedCatalog(f"{label}: missing owner identity")
        if owner not in role_by_name:
            raise UnsupportedCatalog(f"{label}: owner role {owner!r} is not classified")
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(label, ensure_ascii=False) + "\n"
            + f"SET ROLE {ident(owner)};\n{sql.rstrip(';')};\nRESET ROLE;"
        )

    allowed_object_privileges = {
        "schema": {"USAGE", "CREATE"},
        "relation": {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN"},
        "sequence": {"USAGE", "SELECT", "UPDATE"},
        "column": {"SELECT", "INSERT", "UPDATE", "REFERENCES"},
        "type": {"USAGE"},
        "routine": {"EXECUTE"},
    }

    def render_object_privilege(item: dict) -> str:
        object_type = item.get("object_type")
        allowed = allowed_object_privileges.get(object_type)
        privilege = item.get("privilege")
        if allowed is None or privilege not in allowed:
            raise UnsupportedCatalog(f"object privilege: unsupported {object_type!r} privilege {privilege!r}")
        schema, object_name = item.get("schema"), item.get("object_name")
        grantee, grantor = item.get("grantee"), item.get("grantor")
        if not isinstance(grantor, str) or grantor not in role_by_name:
            raise UnsupportedCatalog(f"object privilege: grantor {grantor!r} is not classified")
        if not isinstance(grantee, str) or (grantee != "PUBLIC" and grantee not in role_by_name):
            raise UnsupportedCatalog(f"object privilege: grantee {grantee!r} is not classified")
        if type(item.get("grantable")) is not bool:
            raise UnsupportedCatalog("object privilege: grantable must be a JSON boolean")
        if object_type == "schema":
            if not isinstance(object_name, str) or not object_name:
                raise UnsupportedCatalog("schema privilege: schema identity is missing")
            grant_prefix = f"GRANT {privilege} ON SCHEMA {ident(object_name)} TO"
        elif object_type in ("relation", "sequence", "type"):
            if not isinstance(schema, str) or not schema or not isinstance(object_name, str) or not object_name:
                raise UnsupportedCatalog(f"{object_type} privilege: object identity is incomplete")
            target_kind = {"relation": "TABLE", "sequence": "SEQUENCE", "type": "TYPE"}[object_type]
            grant_prefix = f"GRANT {privilege} ON {target_kind} {qname(schema, object_name)} TO"
        elif object_type == "column":
            subobject = item.get("subobject")
            if not isinstance(schema, str) or not schema or not isinstance(object_name, str) or not object_name or not isinstance(subobject, str) or not subobject:
                raise UnsupportedCatalog("column privilege: table/column identity is incomplete")
            grant_prefix = f"GRANT {privilege} ({ident(subobject)}) ON TABLE {qname(schema, object_name)} TO"
        else:
            subobject = item.get("subobject")
            if not isinstance(schema, str) or not schema or not isinstance(object_name, str) or not object_name or not isinstance(subobject, str):
                raise UnsupportedCatalog("routine privilege: routine identity is incomplete")
            grant_prefix = f"GRANT {privilege} ON ROUTINE {qname(schema, object_name)}({subobject}) TO"
        recipient = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        grant_sql = grant_prefix + " " + recipient
        if item["grantable"]:
            grant_sql += " WITH GRANT OPTION"
        grant_sql += f" GRANTED BY {ident(grantor)}"
        return f"SET ROLE {ident(grantor)};\n{grant_sql};\nRESET ROLE;"

    # Suspend the target's captured event triggers before any schema/object DDL.
    # Refuse unexpected target-only triggers rather than leaving them active.
    event_names = []
    for event in by_kind["event_trigger"]:
        name, owner = event.get("name"), event.get("owner")
        if not isinstance(name, str) or not name or name in event_names:
            raise UnsupportedCatalog("event trigger: missing or duplicate name")
        owner_role = role_by_name.get(owner)
        if owner_role is None or owner_role.get("superuser") is not True:
            raise UnsupportedCatalog(f"event trigger {name}: owner {owner!r} is not a captured superuser")
        event_names.append(name)
    manifest_records = by_kind["snapshot_manifest"]
    if len(manifest_records) > 1:
        raise UnsupportedCatalog("snapshot manifest: duplicate records")
    if manifest_records:
        manifest = manifest_records[0]
        if manifest.get("format_version") != 1:
            raise UnsupportedCatalog("snapshot manifest: unsupported format version")
        families = manifest.get("complete_families")
        if not isinstance(families, list) or any(not isinstance(x, str) or not x for x in families):
            raise UnsupportedCatalog("snapshot manifest: complete_families must be a non-empty-string array")
        if len(families) != len(set(families)):
            raise UnsupportedCatalog("snapshot manifest: duplicate complete family")
        if "event_trigger" not in families:
            raise UnsupportedCatalog("snapshot manifest: event_trigger family is not marked complete")

    inventory_markers = by_kind["event_trigger_inventory"]
    if manifest_records and not inventory_markers:
        raise UnsupportedCatalog(
            "snapshot manifest: complete event_trigger family requires an event-trigger inventory marker"
        )
    if len(inventory_markers) > 1:
        raise UnsupportedCatalog("event trigger inventory: duplicate completeness markers")
    if inventory_markers:
        marker = inventory_markers[0]
        if marker.get("complete") is not True:
            raise UnsupportedCatalog("event trigger inventory: completeness must be explicitly true")
        if type(marker.get("count")) is not int or marker["count"] != len(event_names):
            raise UnsupportedCatalog(
                "event trigger inventory: captured count does not match event-trigger records"
            )
        expected_names = "ARRAY[" + ", ".join(literal(name) for name in sorted(event_names)) + "]::text[]"
        statements.append(
            "DO $kp2eventset$ BEGIN IF EXISTS (SELECT 1 FROM pg_event_trigger e "
            "WHERE NOT (e.evtname = ANY(" + expected_names + "))) "
            "THEN RAISE EXCEPTION 'target has event triggers absent from source snapshot'; "
            "END IF; END $kp2eventset$;"
        )
    for name in sorted(event_names):
        event = next(x for x in by_kind["event_trigger"] if x.get("name") == name)
        suspend = (
            "DO $kp2eventdisable$ BEGIN IF EXISTS (SELECT 1 FROM pg_event_trigger WHERE evtname="
            + literal(name) + ") THEN EXECUTE format('ALTER EVENT TRIGGER %I DISABLE', "
            + literal(name) + "); END IF; END $kp2eventdisable$;"
        )
        append_owned(suspend, event["owner"], f"event trigger suspension {name}")

    def normalize_identity(value: str) -> str:
        value = re.sub(r"\bpg_catalog\.", "", value)
        value = re.sub(r"\s*,\s*", ",", value)
        value = re.sub(r"\s*\(\s*", "(", value)
        value = re.sub(r"\s*\)\s*", ")", value)
        return value

    def routine_identity(value: str) -> str:
        value = normalize_identity(value)
        for prefix in ("function ", "procedure "):
            if value.startswith(prefix):
                return value[len(prefix):]
        return value

    constraint_names = {(x["schema"], x["name"]) for x in by_kind["constraint"]}
    fk_referenced_indexes = {
        (edge.get("referenced_schema"), edge.get("referenced_name"))
        for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges
        if edge.get("object_type") == "table constraint" and edge.get("referenced_type") == "index"
        and isinstance(edge.get("referenced_schema"), str) and isinstance(edge.get("referenced_name"), str)
    }
    # Include supported automatic attachments in the executable graph.
    # A partition child depends on its parent; an index/constraint depends on
    # its table; domain constraints are part of the domain's own CREATE TYPE.
    execution_edges = list(dependency_plan.prerequisite_edges + dependency_plan.ordering_edges)
    # A primary/unique constraint creates its backing index atomically. When an
    # FK depends on that index, map the index prerequisite back to the owning
    # constraint statement so the scheduler cannot emit the FK first.
    index_to_constraint_identity = {}
    for edge in dependency_plan.internal_edges:
        if (edge.get("object_type"), edge.get("referenced_type"), edge.get("dependency_type")) == ("index", "table constraint", "i"):
            index_to_constraint_identity[normalize_identity(edge["object_identity"])] = normalize_identity(edge["referenced_identity"])
    primary_unique_constraint_identities = {
        normalize_identity(f"{obj['name']} on {obj['schema']}.{obj['relation']}")
        for obj in by_kind["constraint"] if obj.get("type") in ("p", "u")
    }
    for edge in dependency_plan.internal_edges:
        if (edge.get("object_type"), edge.get("referenced_type"), edge.get("dependency_type")) != ("index", "table constraint", "i"):
            continue
        if normalize_identity(edge["referenced_identity"]) in primary_unique_constraint_identities:
            if isinstance(edge.get("object_schema"), str) and isinstance(edge.get("object_name"), str):
                constraint_names.add((edge["object_schema"], edge["object_name"]))
    constraint_identities = {
        (obj["schema"], obj["name"]): normalize_identity(f"{obj['name']} on {obj['schema']}.{obj['relation']}")
        for obj in by_kind["constraint"] if obj.get("type") in ("p", "u")
    }
    for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges:
        if edge.get("object_type") == "table constraint" and edge.get("referenced_type") == "index":
            index_identity = normalize_identity(edge["referenced_identity"])
            prerequisite_identity = index_to_constraint_identity.get(index_identity)
            if prerequisite_identity is None:
                fallback = constraint_identities.get((edge.get("referenced_schema"), edge.get("referenced_name")))
                prerequisite_identity = fallback
            if prerequisite_identity is not None:
                execution_edges.append({
                    "object_identity": edge["object_identity"],
                    "referenced_identity": prerequisite_identity,
                })
    for edge in dependency_plan.automatic_edges:
        signature = (edge["object_type"], edge["referenced_type"], edge["dependency_type"])
        if signature == ("domain constraint", "type", "a"):
            continue
        if signature not in {
            ("index", "table column", "a"),
            ("table", "table", "a"),
            ("table constraint", "table column", "a"),
        }:
            raise UnsupportedCatalog(f"automatic dependency attachment {signature!r} has no executable ordering rule")
        execution_edges.append(edge)
    try:
        execution_order = topological_order(execution_edges)
    except DependencyContractError as exc:
        raise UnsupportedCatalog(f"executable dependency graph is invalid: {exc}") from exc
    topological_rank = {}
    for position, identity in enumerate(execution_order):
        normalized = normalize_identity(identity)
        topological_rank[normalized] = position
        topological_rank[routine_identity(normalized)] = position
    for index_identity, constraint_identity in index_to_constraint_identity.items():
        if constraint_identity in topological_rank:
            topological_rank[index_identity] = topological_rank[constraint_identity]

    deferred_domain_identities = {
        normalize_identity(edge["object_identity"])
        for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges
        if edge.get("object_type") == "type"
        and edge.get("referenced_type") in ("function", "procedure")
    }

    def endpoint_phase(kind: str, schema: str | None, name: str | None) -> int:
        if kind == "language":
            return 20 if name in extension_member_languages else 0
        if kind == "event trigger":
            return 100
        if kind == "schema":
            return 10
        if kind == "extension":
            return 20
        if kind == "access method":
            return 25
        if kind == "type":
            identity = normalize_identity(f"{schema}.{name}") if schema and name else ""
            return 45 if identity in deferred_domain_identities else 30
        if kind in ("composite type", "domain constraint"):
            return 30
        if kind == "sequence":
            return 35
        if kind in ("table", "table column"):
            return 40
        if kind in ("function", "procedure"):
            return 45
        if kind == "table constraint":
            return 50
        if kind == "index":
            return 50 if (schema, name) in constraint_names or (schema, name) in fk_referenced_indexes else 65
        if kind in ("view", "view column", "materialized view", "materialized view column"):
            return 60
        raise UnsupportedCatalog(f"dependency endpoint {kind!r} has no executable restore phase")

    # Normal and extension dependencies are scheduled globally from the validated
    # catalog DAG. Family phases are only fallback tie-breakers for objects with
    # no catalog dependency edges; they never override a known prerequisite.
    automatic_table_edges = [
        edge for edge in dependency_plan.automatic_edges
        if edge["object_type"] == "table" and edge["referenced_type"] == "table"
    ]
    try:
        partition_order = topological_order(automatic_table_edges)
    except DependencyContractError as exc:
        raise UnsupportedCatalog(f"partition attachment dependency graph is invalid: {exc}") from exc
    partition_rank = {
        normalize_identity(identity): position
        for position, identity in enumerate(partition_order)
    }

    for edge in dependency_plan.automatic_edges:
        signature = (edge["object_type"], edge["referenced_type"], edge["dependency_type"])
        if signature not in {
            ("index", "table column", "a"),
            ("table", "table", "a"),
            ("table constraint", "table column", "a"),
            ("domain constraint", "type", "a"),
        }:
            raise UnsupportedCatalog(f"automatic dependency attachment {signature!r} has no renderer phase")
        object_phase = endpoint_phase(edge["object_type"], edge.get("object_schema"), edge.get("object_name"))
        referenced_phase = endpoint_phase(edge["referenced_type"], edge.get("referenced_schema"), edge.get("referenced_name"))
        if referenced_phase > object_phase:
            raise UnsupportedCatalog(
                "fixed renderer phases violate automatic dependency order: "
                f"{edge['referenced_identity']} (phase {referenced_phase}) must precede "
                f"{edge['object_identity']} (phase {object_phase})"
            )
        if referenced_phase == object_phase:
            if signature == ("table", "table", "a"):
                ref_rank = partition_rank.get(normalize_identity(edge["referenced_identity"]))
                obj_rank = partition_rank.get(normalize_identity(edge["object_identity"]))
                if ref_rank is None or obj_rank is None or ref_rank >= obj_rank:
                    raise UnsupportedCatalog(
                        "partition parent is not ordered before child: "
                        f"{edge['referenced_identity']} -> {edge['object_identity']}"
                    )
            elif signature != ("domain constraint", "type", "a"):
                raise UnsupportedCatalog(
                    f"same-phase automatic dependency has no deferred attachment plan: {signature!r}"
                )

    extension_member_identities = set()
    extension_member_checks = set()
    extension_member_provider_by_identity = {}
    extension_member_relations = set()
    extension_member_types = set()
    extension_member_access_methods = {}
    extension_member_languages = {}
    # Relation row types are implicit catalog objects created atomically with
    # their extension-owned table/view; the snapshotter intentionally captures
    # the owning relation rather than duplicating a standalone type record.
    extension_member_relation_providers = {
        (edge.get("object_schema"), edge.get("object_name")): edge.get("referenced_name")
        for edge in dependency_plan.prerequisite_edges
        if edge.get("dependency_type") == "e"
        and edge.get("referenced_type") == "extension"
        and edge.get("object_type") in {"table", "view"}
    }
    access_method_records = {
        item.get("name"): item for item in by_kind["access_method"]
        if isinstance(item.get("name"), str) and item.get("name")
    }
    extensions_by_name = {}
    for extension in by_kind["extension"]:
        extension_name = extension.get("name")
        if not isinstance(extension_name, str) or not extension_name or extension_name in extensions_by_name:
            raise UnsupportedCatalog("extension prerequisites: missing or duplicate extension identity")
        extensions_by_name[extension_name] = extension
    routines_by_identity = {
        routine_identity(f"{routine.get('schema')}.{routine.get('name')}({routine.get('identity_args', '')})"): routine
        for routine in by_kind["routine"]
        if routine.get("routine_kind") == "f"
    }
    relation_records = {(x.get("schema"), x.get("name")): x for x in by_kind["relation"]}
    type_records = {(x.get("schema"), x.get("name")): x for x in by_kind["type"]}
    # Validate partition attachments before extension-member filtering or DDL
    # scheduling so a missing parent can never be silently skipped.
    for partition in by_kind["relation"]:
        if partition.get("is_partition") is not True:
            continue
        parent = partition.get("partition_parent")
        if (not isinstance(parent, dict)
                or not isinstance(parent.get("schema"), str) or not parent.get("schema")
                or not isinstance(parent.get("name"), str) or not parent.get("name")):
            raise UnsupportedCatalog(
                f"partition {partition.get('schema')}.{partition.get('name')}: parent identity is missing"
            )
        parent_record = relation_records.get((parent["schema"], parent["name"]))
        if parent_record is None or parent_record.get("relkind") != "p":
            raise UnsupportedCatalog(
                f"partition {partition.get('schema')}.{partition.get('name')}: parent is absent or not a partitioned table"
            )
        bound = partition.get("partition_bound")
        if not isinstance(bound, str) or not bound.startswith(("FOR VALUES", "DEFAULT")):
            raise UnsupportedCatalog(
                f"partition {partition.get('schema')}.{partition.get('name')}: partition bound is missing or unsupported"
            )
    for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges:
        if edge.get("referenced_type") == "extension":
            extension_name = edge.get("referenced_name")
            if not isinstance(extension_name, str) or extension_name not in extensions_by_name:
                raise UnsupportedCatalog(
                    f"extension prerequisite references uncaptured extension {extension_name!r}"
                )
        if edge.get("object_type") == "extension":
            dependent_extension = edge.get("object_name")
            if not isinstance(dependent_extension, str) or dependent_extension not in extensions_by_name:
                raise UnsupportedCatalog(
                    f"extension dependency has uncaptured dependent extension {dependent_extension!r}"
                )
        if edge.get("dependency_type") != "e":
            continue
        extension_name = edge.get("referenced_name")
        extension = extensions_by_name.get(extension_name)
        if extension is None:
            raise UnsupportedCatalog(
                f"extension prerequisite references uncaptured extension {extension_name!r}"
            )
        family, schema, name = edge.get("object_type"), edge.get("object_schema"), edge.get("object_name")
        if family == "function":
            object_identity = routine_identity(edge.get("object_identity", ""))
            if not object_identity:
                raise UnsupportedCatalog("extension member function has no stable identity")
            extension_member_identities.add(object_identity)
            extension_member_provider_by_identity[object_identity] = extension_name
            if object_identity not in extension_member_checks:
                member_check = (
                    "DO $kp2extmember$ DECLARE member_oid oid; BEGIN "
                    "member_oid := to_regprocedure(" + literal(object_identity) + ")::oid; "
                    "IF member_oid IS NULL THEN RAISE EXCEPTION 'extension member function % is missing', "
                    + literal(object_identity) + "; END IF; "
                    "IF NOT EXISTS (SELECT 1 FROM pg_depend d JOIN pg_extension e ON e.oid=d.refobjid "
                    "WHERE d.classid='pg_proc'::regclass AND d.objid=member_oid "
                    "AND d.refclassid='pg_extension'::regclass AND d.deptype='e' "
                    "AND e.extname=" + literal(extension_name) + ") "
                    "THEN RAISE EXCEPTION 'function % is not a member of extension %', "
                    + literal(object_identity) + ", " + literal(extension_name) + "; END IF; "
                    "END $kp2extmember$;"
                )
                statements.append(
                    "-- KP2-SCHEDULE " + json.dumps(f"extension member {object_identity}", ensure_ascii=False)
                    + "\n" + member_check
                )
                extension_member_checks.add(object_identity)
        elif family == "type":
            type_record = type_records.get((schema, name))
            implicit_array = (
                type_record is None and isinstance(name, str) and name.startswith("_")
                and isinstance(edge.get("object_identity"), str)
                and edge["object_identity"].endswith("[]")
            )
            relation = relation_records.get((schema, name))
            implicit_relation_row_type = (
                type_record is None
                and relation is not None
                and extension_member_relation_providers.get((schema, name)) == extension_name
                and relation.get("owner") == extension.get("owner")
            )
            if type_record is None and not implicit_array and not implicit_relation_row_type:
                raise UnsupportedCatalog(
                    f"extension member type {edge.get('object_identity')!r} is not captured"
                )
            if type_record is not None:
                if type_record.get("owner") != extension.get("owner"):
                    raise UnsupportedCatalog(
                        f"extension member type {edge.get('object_identity')!r} owner differs from extension owner"
                    )
                extension_member_types.add((schema, name))
            elif implicit_relation_row_type:
                # The relation DDL is intentionally suppressed as an
                # extension member; CREATE EXTENSION also installs its row type.
                extension_member_types.add((schema, name))
        elif family == "access method":
            if not isinstance(name, str) or name not in access_method_records:
                raise UnsupportedCatalog(
                    f"extension member access method {edge.get('object_identity')!r} is not captured"
                )
            extension_member_access_methods[name] = extension_name
        elif family == "language":
            if not isinstance(name, str) or not name:
                raise UnsupportedCatalog("extension member language has no stable identity")
            extension_member_languages[name] = extension_name
        elif family in {"table", "view"}:
            relation = relation_records.get((schema, name))
            allowed_kinds = {"r", "p"} if family == "table" else {"v"}
            if relation is None or relation.get("relkind") not in allowed_kinds:
                raise UnsupportedCatalog(
                    f"extension member {edge.get('object_identity')!r} is not captured as {family}"
                )
            if relation.get("owner") != extension.get("owner"):
                raise UnsupportedCatalog(
                    f"extension member {edge.get('object_identity')!r} owner differs from extension owner"
                )
            extension_member_relations.add((schema, name))
        else:
            raise UnsupportedCatalog(
                f"extension-owned object family {family!r} has no dedicated extension-member identity renderer"
            )

    for membership in by_kind["role_membership"]:
        required = ("granted_role", "member", "grantor", "admin_option", "inherit_option", "set_option")
        if any(field not in membership for field in required):
            raise UnsupportedCatalog("role membership: incomplete grantor/options record")
        if any(type(membership[field]) is not bool
               for field in ("admin_option", "inherit_option", "set_option")):
            raise UnsupportedCatalog("role membership: ADMIN, INHERIT, and SET options must be JSON booleans")
        if any(not isinstance(membership[field], str) or not membership[field]
               for field in ("granted_role", "member", "grantor")):
            raise UnsupportedCatalog("role membership: role names must be non-empty strings")
        if membership["granted_role"] == membership["member"]:
            raise UnsupportedCatalog("role membership: self-membership is invalid")
        for role_name in (membership["granted_role"], membership["member"], membership["grantor"]):
            if role_name not in role_names:
                raise UnsupportedCatalog(f"role membership: role {role_name} lacks classified role record")
    # A non-superuser grantor must already hold the granted role with
    # ADMIN OPTION. Emit those prerequisite memberships before dependent grants.
    pending = list(by_kind["role_membership"])
    ordered_memberships = []
    while pending:
        ready = []
        for candidate in pending:
            grantor = candidate["grantor"]
            prerequisite = next(
                (m for m in pending
                 if m is not candidate
                 and m["granted_role"] == candidate["granted_role"]
                 and m["member"] == grantor
                 and m["admin_option"] is True),
                None,
            )
            if prerequisite is None:
                ordered_memberships.append(candidate)
                ready.append(candidate)
        if not ready:
            raise UnsupportedCatalog("role memberships contain an unresolved or cyclic grantor dependency")
        for item in ready:
            pending.remove(item)
    for membership in ordered_memberships:
        statements.append(
            f"GRANT {ident(membership['granted_role'])} TO {ident(membership['member'])} "
            f"WITH ADMIN {'OPTION' if membership['admin_option'] else 'FALSE'}, "
            f"INHERIT {'TRUE' if membership['inherit_option'] else 'FALSE'}, "
            f"SET {'TRUE' if membership['set_option'] else 'FALSE'} "
            f"GRANTED BY {ident(membership['grantor'])};"
        )
    schemas = sorted(by_kind["schema"], key=lambda x: x["name"])
    for obj in schemas:
        owner = obj.get("owner")
        if not isinstance(owner, str) or not owner or owner not in role_by_name:
            raise UnsupportedCatalog(f"schema {obj['name']}: missing or unclassified owner")
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(f"schema {obj['name']}", ensure_ascii=False) + "\n"
            + "DO $kp2schema$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_namespace WHERE nspname="
            + literal(obj["name"]) + ") THEN EXECUTE format('CREATE SCHEMA %I AUTHORIZATION %I', "
            + literal(obj["name"]) + ", " + literal(owner) + "); "
            "ELSIF (SELECT pg_get_userbyid(nspowner) FROM pg_namespace WHERE nspname="
            + literal(obj["name"]) + ") <> " + literal(owner) +
            " THEN RAISE EXCEPTION 'schema " + obj["name"] + " owner mismatch'; "
            "END IF; END $kp2schema$;"
        )

    # ALTER DEFAULT PRIVILEGES has no GRANTED BY clause. Preserve exact
    # grantors by supporting only ACL entries granted by the default owner.
    default_privilege_names = {
        "r": ("TABLES", {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER"}),
        "S": ("SEQUENCES", {"USAGE", "SELECT", "UPDATE"}),
        "f": ("FUNCTIONS", {"EXECUTE"}),
        "T": ("TYPES", {"USAGE"}),
    }
    for item in by_kind.get("default_acl", []):
        owner, grantor = item.get("owner"), item.get("grantor")
        schema, grantee = item.get("schema"), item.get("grantee")
        objtype, privilege = item.get("object_type"), item.get("privilege")
        if not isinstance(owner, str) or not owner:
            raise UnsupportedCatalog("default ACL: missing owner identity")
        if grantor != owner:
            raise UnsupportedCatalog(
                f"default ACL for role {owner}: exact grantor {grantor!r} cannot be replayed; "
                "ALTER DEFAULT PRIVILEGES has no GRANTED BY clause"
            )
        if objtype not in default_privilege_names:
            raise UnsupportedCatalog(f"default ACL: unsupported object type {objtype!r}")
        target, allowed = default_privilege_names[objtype]
        if privilege not in allowed:
            raise UnsupportedCatalog(f"default ACL: unsupported {target.lower()} privilege {privilege!r}")
        if not isinstance(grantee, str) or not grantee:
            raise UnsupportedCatalog("default ACL: missing grantee identity")
        if type(item.get("grantable")) is not bool:
            raise UnsupportedCatalog("default ACL: grantable must be a JSON boolean")
        recipient = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        sql = f"ALTER DEFAULT PRIVILEGES FOR ROLE {ident(owner)}"
        if schema is not None:
            if not isinstance(schema, str) or not schema:
                raise UnsupportedCatalog("default ACL: schema must be null or a non-empty identifier")
            sql += f" IN SCHEMA {ident(schema)}"
        sql += f" GRANT {privilege} ON {target} TO {recipient}"
        if item["grantable"]:
            sql += " WITH GRANT OPTION"
        statements.append(f"SET ROLE {ident(owner)};\n{sql};\nRESET ROLE;")


    for item in by_kind.get("privilege", []):
        if item.get("object_type") == "schema":
            schema_name = item.get("object_name")
            if not isinstance(schema_name, str) or not schema_name:
                raise UnsupportedCatalog("schema privilege: schema identity is missing")
            statements.append(
                "-- KP2-SCHEDULE " + json.dumps(f"schema privilege {schema_name}", ensure_ascii=False)
                + "\n" + render_object_privilege(item)
            )

    # Install extension prerequisites before extension-dependent objects.
    extension_records = by_kind["extension"]
    extension_names = {
        ext.get("name") for ext in extension_records
        if isinstance(ext.get("name"), str) and ext.get("name")
    }
    if len(extension_names) != len(extension_records):
        raise UnsupportedCatalog("extension inventory contains a missing or duplicate name")

    def extension_identity(value: str) -> str:
        value = normalize_identity(value)
        return value[len("extension "):] if value.startswith("extension ") else value

    access_method_records_by_name = {
        item.get("name"): item for item in by_kind["access_method"]
        if isinstance(item.get("name"), str) and item.get("name")
    }
    extension_rank_by_name = {}
    for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges:
        if edge["referenced_type"] == "extension":
            prerequisite = edge.get("referenced_name")
            if prerequisite not in extension_names:
                raise UnsupportedCatalog(
                    f"uncaptured extension prerequisite {prerequisite!r}"
                )
            if extension_identity(edge["referenced_identity"]) != prerequisite:
                raise UnsupportedCatalog(
                    f"extension prerequisite identity/name mismatch for {prerequisite!r}"
                )
            rank = topological_rank.get(normalize_identity(edge["referenced_identity"]))
            if rank is not None:
                extension_rank_by_name[prerequisite] = min(
                    extension_rank_by_name.get(prerequisite, rank), rank
                )
        if edge["object_type"] == "extension":
            dependent = edge.get("object_name")
            if dependent not in extension_names:
                raise UnsupportedCatalog(
                    f"uncaptured dependent extension {dependent!r}"
                )
            if extension_identity(edge["object_identity"]) != dependent:
                raise UnsupportedCatalog(
                    f"dependent extension identity/name mismatch for {dependent!r}"
                )
            rank = topological_rank.get(normalize_identity(edge["object_identity"]))
            if rank is not None:
                extension_rank_by_name[dependent] = min(
                    extension_rank_by_name.get(dependent, rank), rank
                )
        if edge["object_type"] == "access method":
            method_name = edge.get("object_name")
            method = access_method_records_by_name.get(method_name)
            if method is not None:
                method_identity = normalize_identity(edge["object_identity"])
                if method_identity.startswith("access method "):
                    method_identity = method_identity[len("access method "):]
                if method_identity != method_name:
                    raise UnsupportedCatalog(
                        f"extension-owned access method {method_name!r}: identity/name mismatch"
                    )
    rendered_extension_names = set()
    for ext in sorted(
        by_kind["extension"],
        key=lambda x: (extension_rank_by_name.get(x.get("name"), 10**9), x.get("name", "")),
    ):
        name, version, schema, owner = (ext.get("name"), ext.get("version"), ext.get("schema"), ext.get("owner"))
        if not all(isinstance(v, str) and v for v in (name, version, schema, owner)):
            raise UnsupportedCatalog("extension: name, version, schema and owner are required")
        if name in rendered_extension_names:
            raise UnsupportedCatalog(f"extension {name}: duplicate record")
        rendered_extension_names.add(name)
        if type(ext.get("relocatable")) is not bool:
            raise UnsupportedCatalog(f"extension {name}: relocatable must be a JSON boolean")
        owner_role = role_by_name.get(owner)
        if owner_role is None or owner_role.get("superuser") is not True:
            raise UnsupportedCatalog(f"extension {name}: owner {owner!r} is not a captured superuser")
        create = f"CREATE EXTENSION IF NOT EXISTS {ident(name)} WITH SCHEMA {ident(schema)} VERSION {literal(version)}"
        append_owned(create, owner, f"extension {name}")
        check = (
            "DO $kp2ext$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_extension e "
            "JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname=" + literal(name) +
            " AND e.extversion=" + literal(version) + " AND n.nspname=" + literal(schema) +
            " AND pg_get_userbyid(e.extowner)=" + literal(owner) +
            " AND e.extrelocatable=" + str(ext["relocatable"]).lower() +
            ") THEN RAISE EXCEPTION 'extension " + name +
            " does not match captured version/schema/owner/relocatability'; END IF; END $kp2ext$;"
        )
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(f"extension check {name}", ensure_ascii=False)
            + "\n" + check
        )

    # Extension-owned procedural languages are supplied by their extension.
    # Verify the catalog membership after installing the provider; never emit
    # CREATE LANGUAGE for an extension member.
    for language_name, extension_name in sorted(extension_member_languages.items()):
        language_check = (
            "DO $kp2extlanguage$ BEGIN IF NOT EXISTS ("
            "SELECT 1 FROM pg_language l JOIN pg_depend d "
            "ON d.classid='pg_language'::regclass AND d.objid=l.oid "
            "AND d.refclassid='pg_extension'::regclass AND d.deptype='e' "
            "JOIN pg_extension e ON e.oid=d.refobjid "
            "WHERE l.lanname=" + literal(language_name) +
            " AND e.extname=" + literal(extension_name) +
            ") THEN RAISE EXCEPTION 'extension language % is missing or not owned by extension %', "
            + literal(language_name) + ", " + literal(extension_name) +
            "; END IF; END $kp2extlanguage$;"
        )
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(language_name, ensure_ascii=False)
            + "\n" + language_check
        )

    # PostgreSQL 17 parameter ACLs are shared catalog privileges. Preserve the
    # exact grantor and each SET / ALTER SYSTEM bit without exporting GUC values.
    for item in by_kind.get("parameter_acl", []):
        parameter = item.get("parameter")
        grantee = item.get("grantee")
        grantor = item.get("grantor")
        privilege = item.get("privilege")
        grantable = item.get("grantable")
        if not isinstance(parameter, str) or not parameter:
            raise UnsupportedCatalog("parameter ACL: missing parameter identity")
        parameter_parts = parameter.split(".")
        if any(not part for part in parameter_parts):
            raise UnsupportedCatalog(f"parameter ACL {parameter!r}: invalid parameter identifier")
        parameter_sql = ".".join(ident(part) for part in parameter_parts)
        if not isinstance(grantor, str) or grantor not in role_by_name:
            raise UnsupportedCatalog(f"parameter ACL {parameter}: grantor is not a classified role")
        if not isinstance(grantee, str) or (grantee != "PUBLIC" and grantee not in role_by_name):
            raise UnsupportedCatalog(f"parameter ACL {parameter}: grantee is not classified")
        if privilege not in {"SET", "ALTER SYSTEM"}:
            raise UnsupportedCatalog(f"parameter ACL {parameter}: unsupported privilege {privilege!r}")
        if type(grantable) is not bool or (grantee == "PUBLIC" and grantable):
            raise UnsupportedCatalog(f"parameter ACL {parameter}: invalid grant option state")
        recipient = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        sql = f"GRANT {privilege} ON PARAMETER {parameter_sql} TO {recipient}"
        if grantable:
            sql += " WITH GRANT OPTION"
        sql += f" GRANTED BY {ident(grantor)}"
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(f"parameter ACL {parameter}", ensure_ascii=False) + "\n"
            + f"SET ROLE {ident(grantor)};\n{sql};\nRESET ROLE;"
        )

    # Generic comments for schema, extension, language, access method,
    # database and role objects. Relation and column comments are emitted
    # alongside their owning object records above.
    comment_keywords = {
        "schema": "SCHEMA",
        "extension": "EXTENSION",
        "language": "LANGUAGE",
        "access method": "ACCESS METHOD",
        "database": "DATABASE",
        "role": "ROLE",
    }
    for item in by_kind.get("comment", []):
        object_type = item.get("object_type")
        name = item.get("name")
        description = item.get("description")
        keyword = comment_keywords.get(object_type)
        if keyword is None:
            raise UnsupportedCatalog(f"comment: unsupported object family {object_type!r}")
        if not isinstance(name, str) or not name:
            raise UnsupportedCatalog(f"comment on {object_type}: missing object identity")
        if not isinstance(description, str):
            raise UnsupportedCatalog(f"comment on {object_type} {name}: description must be text")
        if object_type == "database":
            comment_sql = (
                "DO $kp2dbcomment$ BEGIN "
                "EXECUTE format('COMMENT ON DATABASE %I IS %L', current_database(), "
                + literal(description) + "); END $kp2dbcomment$"
            )
        else:
            comment_sql = f"COMMENT ON {keyword} {ident(name)} IS {literal(description)}"
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(f"comment {name}", ensure_ascii=False)
            + "\n" + comment_sql + ";"
        )

    # Access methods are prerequisites supplied by PostgreSQL or an extension.
    # KP2 validates the exact target handler/type and never invents CREATE ACCESS METHOD DDL.
    access_method_names = set()
    for access_method in sorted(by_kind["access_method"], key=lambda x: x.get("name", "")):
        name = access_method.get("name")
        am_type = access_method.get("type")
        handler = access_method.get("handler")
        if not isinstance(name, str) or not name or name in access_method_names:
            raise UnsupportedCatalog("access method: missing or duplicate name")
        access_method_names.add(name)
        if am_type not in {"i", "t"}:
            raise UnsupportedCatalog(f"access method {name}: invalid access-method type {am_type!r}")
        if handler is not None and (not isinstance(handler, str) or not handler):
            raise UnsupportedCatalog(f"access method {name}: handler must be null or a non-empty identity")
        expected_handler = literal(handler) if handler is not None else "NULL::text"
        provider = extension_member_access_methods.get(name)
        provider_clause = ""
        if provider is not None:
            provider_clause = (
                " AND EXISTS (SELECT 1 FROM pg_depend d "
                "JOIN pg_extension e ON e.oid=d.refobjid "
                "WHERE d.classid='pg_am'::regclass AND d.objid=am.oid "
                "AND d.refclassid='pg_extension'::regclass AND d.deptype='e' "
                "AND e.extname=" + literal(provider) + ")"
            )
        statements.append(
            "-- KP2-SCHEDULE " + json.dumps(f"access method {name}", ensure_ascii=False) + "\n"
            + "DO $kp2am$ DECLARE actual_type text; actual_handler text; BEGIN "
            "SELECT am.amtype::text, CASE WHEN am.amhandler=0 THEN NULL "
            "ELSE am.amhandler::regprocedure::text END INTO actual_type,actual_handler "
            "FROM pg_am am WHERE am.amname=" + literal(name) + provider_clause + "; "
            "IF NOT FOUND OR actual_type IS DISTINCT FROM " + literal(am_type) +
            " OR actual_handler IS DISTINCT FROM " + expected_handler +
            " THEN RAISE EXCEPTION 'access method " + name +
            " missing or differs from captured type/handler or provider extension membership'; END IF; END $kp2am$;"
        )

    # Enum and domain types are currently supported; all other type kinds fail.
    for obj in sorted(by_kind["type"], key=lambda x: (topological_rank.get(normalize_identity(f"{x['schema']}.{x['name']}"), 10**9), x["schema"], x["name"])):
        if (obj["schema"], obj["name"]) in extension_member_types:
            continue
        name = qname(obj["schema"], obj["name"])
        if obj.get("type_kind") == "e":
            labels = obj.get("definition")
            if not isinstance(labels, list) or not labels:
                raise UnsupportedCatalog(f"enum {name}: missing labels")
            append_owned(f"CREATE TYPE {name} AS ENUM ({', '.join(literal(x) for x in labels)})", obj.get("owner"), f"enum {name}")
        elif obj.get("type_kind") == "d":
            definition = obj.get("definition") or {}
            base = definition.get("base")
            if not base:
                raise UnsupportedCatalog(f"domain {name}: missing base type")
            sql = f"CREATE DOMAIN {name} AS {base}"
            if definition.get("default") is not None:
                sql += f" DEFAULT {definition['default']}"
            if definition.get("not_null"):
                sql += " NOT NULL"
            for constraint in definition.get("domain_constraints") or []:
                sql += f" CONSTRAINT {ident(constraint['name'])} {constraint['definition']}"
            append_owned(sql, obj.get("owner"), f"domain {name}")
        elif obj.get("type_kind") == "c":
            attributes = obj.get("definition")
            if not isinstance(attributes, list) or not attributes:
                raise UnsupportedCatalog(f"composite type {name}: missing attributes")
            definitions = []
            for attribute in attributes:
                if not isinstance(attribute, dict) or not isinstance(attribute.get("name"), str) or not attribute.get("type"):
                    raise UnsupportedCatalog(f"composite type {name}: incomplete attribute definition")
                part = f"{ident(attribute['name'])} {attribute['type']}"
                if attribute.get("collation") is not None:
                    if not isinstance(attribute["collation"], str) or not attribute["collation"]:
                        raise UnsupportedCatalog(f"composite type {name}: invalid collation")
                    part += f" COLLATE {attribute['collation']}"
                definitions.append(part)
            append_owned(f"CREATE TYPE {name} AS (" + ", ".join(definitions) + ")",
                         obj.get("owner"), f"composite type {name}")
        else:
            raise UnsupportedCatalog(f"type {name}: unsupported type_kind {obj.get('type_kind')!r}")

    identity_sequences = {}
    used_identity_sequences = set()
    for seq in by_kind["sequence"]:
        owned_by = seq.get("owned_by")
        if owned_by and owned_by.get("dependency_type") == "i":
            key = (owned_by.get("schema"), owned_by.get("table"), owned_by.get("column"))
            if not all(isinstance(v, str) and v for v in key) or key in identity_sequences:
                raise UnsupportedCatalog(f"identity sequence {seq.get('schema')}.{seq.get('name')}: invalid or duplicate owning column")
            identity_sequences[key] = seq

    for obj in sorted(by_kind["sequence"], key=lambda x: (topological_rank.get(normalize_identity(f"{x['schema']}.{x['name']}"), 10**9), x["schema"], x["name"])):
        name = qname(obj["schema"], obj["name"])
        data_type = obj.get("data_type")
        if not data_type:
            raise UnsupportedCatalog(f"sequence {name}: missing data type")
        owned_by = obj.get("owned_by")
        if owned_by and owned_by.get("dependency_type") == "i":
            continue
        if owned_by and owned_by.get("dependency_type") not in ("a",):
            raise UnsupportedCatalog(f"sequence {name}: unsupported ownership dependency {owned_by.get('dependency_type')!r}")
        append_owned(
            f"CREATE SEQUENCE {name} AS {data_type} INCREMENT BY {obj['increment']} "
            f"MINVALUE {obj['min']} MAXVALUE {obj['max']} START WITH {obj['start']} "
            f"CACHE {obj['cache']}" + (" CYCLE" if obj.get("cycle") else " NO CYCLE"),
            obj.get("owner"), f"sequence {name}"
        )

    relations = {(x["schema"], x["name"]): x for x in by_kind["relation"] if x.get("relkind") != "S"}
    columns: dict[tuple[str, str], list[dict]] = defaultdict(list)
    for col in by_kind["column"]:
        columns[(col["schema"], col["relation"])].append(col)

    # Tables first, with column defaults/identity and nullability. Constraints
    # are emitted later so foreign keys can refer to any table in the snapshot.
    for key, rel in sorted(
        relations.items(),
        key=lambda pair: (
            bool(pair[1].get("is_partition")),
            partition_rank.get(normalize_identity(f"{pair[0][0]}.{pair[0][1]}"), 10**9),
            topological_rank.get(normalize_identity(f"{pair[0][0]}.{pair[0][1]}"), 10**9),
            pair[0],
        ),
    ):
        schema, name = key
        kind = rel.get("relkind")
        if (schema, name) in extension_member_relations:
            continue
        if kind in ("v", "m"):
            continue
        if rel.get("is_partition"):
            parent = rel.get("partition_parent")
            bound = rel.get("partition_bound")
            if not isinstance(parent, dict) or not isinstance(parent.get("schema"), str) or not isinstance(parent.get("name"), str):
                raise UnsupportedCatalog(f"partition {schema}.{name}: parent identity is missing")
            parent_rel = relations.get((parent["schema"], parent["name"]))
            if parent_rel is None or parent_rel.get("relkind") != "p":
                raise UnsupportedCatalog(f"partition {schema}.{name}: parent is absent or not a partitioned table")
            if not isinstance(bound, str) or not bound.startswith(("FOR VALUES", "DEFAULT")):
                raise UnsupportedCatalog(f"partition {schema}.{name}: partition bound is missing or unsupported")
            access_method = rel.get("access_method")
            if not isinstance(access_method, str) or access_method not in access_method_names:
                raise UnsupportedCatalog(
                    f"partition {schema}.{name}: access method {access_method!r} is not captured"
                )
            # PARTITION OF uses the session default table access method when
            # PostgreSQL creates the child storage. Pin the captured method
            # around this statement so a target's default (e.g. OrioleDB)
            # cannot silently change the restored partition.
            partition_sql = (
                f"SET default_table_access_method = {literal(access_method)};\n"
                f"CREATE TABLE {qname(schema, name)} PARTITION OF "
                f"{qname(parent['schema'], parent['name'])} {bound};\n"
                "RESET default_table_access_method;"
            )
            append_owned(
                partition_sql,
                rel.get("owner"), f"partition {schema}.{name}"
            )
            continue
        if kind not in ("r", "p"):
            raise UnsupportedCatalog(f"relation {schema}.{name}: unsupported relkind {kind!r}")
        if kind == "r":
            access_method = rel.get("access_method")
            if not isinstance(access_method, str) or access_method not in access_method_names:
                raise UnsupportedCatalog(
                    f"relation {schema}.{name}: access method {access_method!r} is not captured"
                )
        if kind == "p" and not rel.get("partition_key"):
            raise UnsupportedCatalog(f"partitioned table {schema}.{name}: partition key is missing")
        cols = sorted(columns.get(key, []), key=lambda x: x["ordinal"])
        if not cols:
            raise UnsupportedCatalog(f"table {schema}.{name}: no column records")
        defs = []
        for col in cols:
            part = f"{ident(col['name'])} {col['type']}"
            generated = col.get("generated")
            identity = col.get("identity")
            if generated:
                if generated != "s" or identity:
                    raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: unsupported generated/identity combination")
                expression = col.get("default")
                if not isinstance(expression, str) or not expression:
                    raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: generated expression is missing")
                part += f" GENERATED ALWAYS AS ({expression}) STORED"
            elif identity:
                if identity not in ("a", "d"):
                    raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: unsupported identity mode {identity!r}")
                seq_key = (schema, name, col["name"])
                seq = identity_sequences.get(seq_key)
                if seq is None:
                    raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: identity sequence record is missing")
                if seq.get("schema") != schema or seq.get("owner") != rel.get("owner") or seq.get("data_type") != col["type"]:
                    raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: identity sequence schema/owner/type mismatch")
                mode = "ALWAYS" if identity == "a" else "BY DEFAULT"
                options = (
                    f"START WITH {seq['start']} INCREMENT BY {seq['increment']} "
                    f"MINVALUE {seq['min']} MAXVALUE {seq['max']} CACHE {seq['cache']} "
                    + ("CYCLE" if seq.get("cycle") else "NO CYCLE")
                )
                part += f" GENERATED {mode} AS IDENTITY ({options})"
                used_identity_sequences.add(seq_key)
            elif col.get("default") is not None:
                part += f" DEFAULT {col['default']}"
            if col.get("not_null"):
                part += " NOT NULL"
            defs.append(part)
        suffix = f") USING {ident(rel['access_method'])}" if kind == "r" else f") PARTITION BY {rel['partition_key']}"
        append_owned(f"CREATE TABLE {qname(schema, name)} (\n  " + ",\n  ".join(defs) + "\n" + suffix,
                     rel.get("owner"), f"relation {schema}.{name}")
        if rel.get("rls_enabled"):
            statements.append(f"ALTER TABLE {qname(schema, name)} ENABLE ROW LEVEL SECURITY;")
        if rel.get("rls_forced"):
            statements.append(f"ALTER TABLE {qname(schema, name)} FORCE ROW LEVEL SECURITY;")

    if used_identity_sequences != set(identity_sequences):
        missing = sorted(set(identity_sequences) - used_identity_sequences)
        raise UnsupportedCatalog(f"identity sequences do not map to captured identity columns: {missing!r}")
    for seq_key, seq in identity_sequences.items():
        schema, table, column = seq_key
        owner = seq.get("owner")
        if not isinstance(owner, str) or not owner:
            raise UnsupportedCatalog(f"identity sequence {seq['schema']}.{seq['name']}: owner missing")
        rename_sql = (
            "DO $kp2identity$ DECLARE seq_oid regclass; seq_schema text; seq_name text; seq_owner text; "
            "BEGIN seq_oid := pg_get_serial_sequence("
            + literal(qname(schema, table)) + ", " + literal(column) + ")::regclass; "
            "IF seq_oid IS NULL THEN RAISE EXCEPTION 'identity sequence missing for "
            + schema + "." + table + "." + column + "'; END IF; "
            "SELECT n.nspname,c.relname,pg_get_userbyid(c.relowner) INTO seq_schema,seq_name,seq_owner "
            "FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.oid=seq_oid; "
            "IF seq_schema <> " + literal(schema) + " OR seq_owner <> " + literal(owner) +
            " THEN RAISE EXCEPTION 'identity sequence schema/owner mismatch'; END IF; "
            "IF seq_name <> " + literal(seq["name"]) +
            " THEN EXECUTE format('ALTER SEQUENCE %s RENAME TO %I',seq_oid," + literal(seq["name"]) + "); END IF; "
            "END $kp2identity$;"
        )
        append_owned(rename_sql, owner, f"identity sequence {schema}.{seq['name']}")

    for seq in by_kind["sequence"]:
        owned_by = seq.get("owned_by")
        if not owned_by or owned_by.get("dependency_type") != "a":
            continue
        schema, name = seq["schema"], seq["name"]
        table_key = (owned_by.get("schema"), owned_by.get("table"))
        table = relations.get(table_key)
        if table is None or not isinstance(owned_by.get("column"), str):
            raise UnsupportedCatalog(f"sequence {schema}.{name}: owning table/column is unresolved")
        if seq.get("owner") != table.get("owner"):
            raise UnsupportedCatalog(f"sequence {schema}.{name}: sequence and owning table have different owners")
        append_owned(
            f"ALTER SEQUENCE {qname(schema, name)} OWNED BY {qname(table_key[0], table_key[1])}.{ident(owned_by['column'])}",
            seq.get("owner"), f"sequence ownership {schema}.{name}"
        )

    for obj in sorted(
        by_kind["routine"],
        key=lambda x: (
            topological_rank.get(
                normalize_identity(f"{x['schema']}.{x['name']}({x.get('identity_args', '')})"),
                10**9,
            ),
            x["schema"], x["name"], x["identity_args"],
        ),
    ):
        identity = f"{obj['schema']}.{obj['name']}({obj.get('identity_args', '')})"
        if normalize_identity(identity) in extension_member_identities:
            continue
        definition = obj.get("definition")
        if not definition or not definition.lstrip().upper().startswith(("CREATE FUNCTION", "CREATE OR REPLACE FUNCTION", "CREATE PROCEDURE", "CREATE OR REPLACE PROCEDURE")):
            raise UnsupportedCatalog(f"routine {obj['schema']}.{obj['name']}: unsupported or missing definition")
        append_owned(definition.rstrip(";"), obj.get("owner"), f"routine {identity}")

    constraint_rank_by_key = {}
    index_rank_by_key = {}
    # pg_identify_object uses the backing-index identity for PK/UNIQUE
    # prerequisites and the constraint identity for FK/CHECK dependencies.
    # Resolve both forms to the actual ALTER TABLE ADD CONSTRAINT statement.
    for obj in by_kind["constraint"]:
        identities = [f"{obj['name']} on {obj['schema']}.{obj['relation']}"]
        if obj.get("type") in ("p", "u"):
            identities.append(f"{obj['schema']}.{obj['name']}")
        ranks = [
            topological_rank[normalize_identity(identity)]
            for identity in identities
            if normalize_identity(identity) in topological_rank
        ]
        if ranks:
            constraint_rank_by_key[(obj["schema"], obj["name"])] = min(ranks)
    for edge in dependency_plan.prerequisite_edges + dependency_plan.ordering_edges:
        if edge["object_type"] == "index":
            key = (edge.get("object_schema"), edge.get("object_name"))
            rank = topological_rank.get(normalize_identity(edge["object_identity"]))
            if all(isinstance(part, str) and part for part in key) and rank is not None:
                index_rank_by_key[key] = min(index_rank_by_key.get(key, rank), rank)
        if edge["referenced_type"] == "index":
            key = (edge.get("referenced_schema"), edge.get("referenced_name"))
            rank = topological_rank.get(normalize_identity(edge["referenced_identity"]))
            if all(isinstance(part, str) and part for part in key) and rank is not None:
                index_rank_by_key[key] = min(index_rank_by_key.get(key, rank), rank)

    def constraint_rank(obj: dict) -> tuple[int, int, str, str, str]:
        key = (obj["schema"], obj["name"])
        # PK/UNIQUE dependencies are often reported against their backing
        # index identity, not the constraint identity. Fold that DAG rank
        # into the corresponding ALTER TABLE ADD CONSTRAINT statement.
        rank = min(
            constraint_rank_by_key.get(key, 10**9),
            index_rank_by_key.get(key, 10**9),
        )
        # Without an explicit catalog edge, unique/primary indexes must exist
        # before foreign keys can reference them.
        fallback_priority = {"p": 0, "u": 1, "f": 2, "c": 3}.get(obj.get("type"), 9)
        return (rank, fallback_priority, obj["schema"], obj["relation"], obj["name"])

    for obj in sorted(by_kind["constraint"], key=constraint_rank):
        if (obj["schema"], obj["relation"]) in extension_member_relations:
            continue
        if obj.get("type") not in ("p", "u", "f", "c"):
            raise UnsupportedCatalog(
                f"constraint {obj['schema']}.{obj['relation']}.{obj['name']}: "
                f"unsupported type {obj.get('type')!r}"
            )
        sql = (
            f"ALTER TABLE {qname(obj['schema'], obj['relation'])} "
            f"ADD CONSTRAINT {ident(obj['name'])} {obj['definition']}"
        )
        if not obj.get("validated", True):
            sql += " NOT VALID"
        rel_owner = relations.get((obj["schema"], obj["relation"]), {}).get("owner")
        append_owned(
            sql, rel_owner,
            f"constraint {obj['schema']}.{obj['relation']}.{obj['name']}"
        )

    for obj in sorted(
        by_kind["relation"],
        key=lambda x: (
            topological_rank.get(
                normalize_identity(f"{x['schema']}.{x['name']}"),
                10**9,
            ),
            x["schema"], x["name"]
        ),
    ):
        if (obj["schema"], obj["name"]) in extension_member_relations:
            continue
        if obj.get("relkind") == "v":
            definition = obj.get("view_definition")
            if not definition:
                raise UnsupportedCatalog(f"view {obj['schema']}.{obj['name']}: missing definition")
            append_owned(
                f"CREATE VIEW {qname(obj['schema'], obj['name'])} AS\n{definition}",
                obj.get("owner"), f"view {obj['schema']}.{obj['name']}"
            )
        elif obj.get("relkind") == "m":
            definition = obj.get("view_definition")
            if not definition or type(obj.get("materialized_view_populated")) is not bool:
                raise UnsupportedCatalog(
                    f"materialized view {obj['schema']}.{obj['name']}: definition/populated state missing"
                )
            access_method = obj.get("access_method")
            if not isinstance(access_method, str) or not access_method:
                raise UnsupportedCatalog(
                    f"materialized view {obj['schema']}.{obj['name']}: access method missing"
                )
            population = "WITH DATA" if obj["materialized_view_populated"] else "WITH NO DATA"
            append_owned(
                f"CREATE MATERIALIZED VIEW {qname(obj['schema'], obj['name'])} USING {ident(access_method)} AS\n{definition.rstrip().rstrip(';')}\n{population}",
                obj.get("owner"), f"materialized view {obj['schema']}.{obj['name']}"
            )

    for obj in sorted(
        by_kind["index"],
        key=lambda x: (
            index_rank_by_key.get((x["schema"], x["name"]), 10**9),
            topological_rank.get(normalize_identity(f"{x['schema']}.{x['name']}"), 10**9),
            x["schema"], x["name"]
        ),
    ):
        if (obj["schema"], obj.get("table")) in extension_member_relations:
            continue
        if (obj["schema"], obj["name"]) in constraint_names:
            continue
        if not obj.get("valid") or not obj.get("ready"):
            raise UnsupportedCatalog(f"index {obj['schema']}.{obj['name']}: invalid or not ready")
        definition = obj.get("definition")
        if not definition or not definition.upper().startswith("CREATE "):
            raise UnsupportedCatalog(f"index {obj['schema']}.{obj['name']}: missing CREATE definition")
        table_owner = relations.get((obj["schema"], obj.get("table")), {}).get("owner")
        append_owned(definition, table_owner, f"index {obj['schema']}.{obj['name']}")

    for obj in sorted(by_kind["policy"], key=lambda x: (x["schema"], x["table"], x["name"])):
        if (obj["schema"], obj["table"]) in extension_member_relations:
            continue
        cmd = {"r": "SELECT", "a": "INSERT", "w": "UPDATE", "d": "DELETE", "*": "ALL"}.get(obj.get("command"))
        if not cmd:
            raise UnsupportedCatalog(f"policy {obj['schema']}.{obj['table']}.{obj['name']}: unknown command")
        roles = obj.get("roles") or []
        if not roles:
            raise UnsupportedCatalog(f"policy {obj['schema']}.{obj['table']}.{obj['name']}: missing roles")
        role_sql = ", ".join("PUBLIC" if r == "PUBLIC" else ident(r) for r in roles)
        sql = f"CREATE POLICY {ident(obj['name'])} ON {qname(obj['schema'], obj['table'])} AS {'PERMISSIVE' if obj.get('permissive') else 'RESTRICTIVE'} FOR {cmd} TO {role_sql}"
        if obj.get("using") is not None:
            sql += f" USING ({obj['using']})"
        if obj.get("check") is not None:
            sql += f" WITH CHECK ({obj['check']})"
        table_owner = relations.get((obj["schema"], obj["table"]), {}).get("owner")
        append_owned(sql, table_owner, f"policy {obj['schema']}.{obj['table']}.{obj['name']}")

    for obj in sorted(by_kind["trigger"], key=lambda x: (x["schema"], x["table"], x["name"])):
        if (obj["schema"], obj["table"]) in extension_member_relations:
            continue
        if obj.get("internal"):
            raise UnsupportedCatalog(f"trigger {obj['schema']}.{obj['table']}.{obj['name']}: internal trigger unexpectedly present")
        definition = obj.get("definition")
        if not definition:
            raise UnsupportedCatalog(f"trigger {obj['schema']}.{obj['table']}.{obj['name']}: missing definition")
        table_owner = relations.get((obj["schema"], obj["table"]), {}).get("owner")
        append_owned(definition, table_owner, f"trigger {obj['schema']}.{obj['table']}.{obj['name']}")
        if obj.get("enabled") in ("D", "R", "A"):
            mode = {"D": "DISABLE", "R": "ENABLE REPLICA", "A": "ENABLE ALWAYS"}[obj["enabled"]]
            append_owned(f"ALTER TABLE {qname(obj['schema'], obj['table'])} {mode} TRIGGER {ident(obj['name'])}", table_owner, f"trigger state {obj['schema']}.{obj['table']}.{obj['name']}")

    # Preserve comments on supported relation and column families. Other
    # pg_description/pg_shdescription families are explicitly inventoried as
    # unsupported by the snapshotter.
    for schema in sorted(by_kind["schema"], key=lambda x: x.get("name", "")):
        comment = schema.get("comment")
        if comment is not None:
            append_owned(
                f"COMMENT ON SCHEMA {ident(schema['name'])} IS {literal(comment)}",
                schema.get("owner"),
                f"comment {schema['name']}",
            )
    relation_comment_kinds = {
        "r": "TABLE", "p": "TABLE", "v": "VIEW",
        "m": "MATERIALIZED VIEW", "S": "SEQUENCE",
    }
    for relation in sorted(by_kind["relation"], key=lambda x: (x.get("schema", ""), x.get("name", ""))):
        comment = relation.get("comment")
        if comment is None:
            continue
        relkind = relation.get("relkind")
        command = relation_comment_kinds.get(relkind)
        if command is None:
            raise UnsupportedCatalog(
                f"comment on relation {relation.get('schema')}.{relation.get('name')}: unsupported relkind {relkind!r}"
            )
        append_owned(
            f"COMMENT ON {command} {qname(relation['schema'], relation['name'])} IS {literal(comment)}",
            relation.get("owner"),
            f"comment {relation['schema']}.{relation['name']}",
        )
    for column in sorted(by_kind["column"], key=lambda x: (x.get("schema", ""), x.get("relation", ""), x.get("ordinal", 0))):
        comment = column.get("comment")
        if comment is None:
            continue
        relation = relations.get((column.get("schema"), column.get("relation")))
        if relation is None:
            raise UnsupportedCatalog(
                f"column comment {column.get('schema')}.{column.get('relation')}.{column.get('name')}: relation is not captured"
            )
        append_owned(
            f"COMMENT ON COLUMN {qname(column['schema'], column['relation'])}.{ident(column['name'])} IS {literal(comment)}",
            relation.get("owner"),
            f"comment {column['schema']}.{column['relation']}.{column['name']}",
        )

    # Resolve the destination database at execution time: source and target names differ.
    for item in by_kind.get("database_acl", []):
        owner = item.get("owner")
        if not isinstance(owner, str) or not owner:
            raise UnsupportedCatalog("database ACL: missing owner identity")
        statements.append(
            "DO $kp2dbowner$ BEGIN EXECUTE format("
            + literal("ALTER DATABASE %I OWNER TO %I")
            + ", current_database(), " + literal(owner)
            + "); END $kp2dbowner$;"
        )
    allowed_database_privileges = {"CONNECT", "CREATE", "TEMPORARY"}
    for item in by_kind.get("privilege", []):
        if item.get("object_type") != "database":
            continue
        privilege = item.get("privilege")
        grantee = item.get("grantee")
        grantor = item.get("grantor")
        if privilege not in allowed_database_privileges:
            raise UnsupportedCatalog(f"database privilege: unsupported privilege {privilege!r}")
        if not isinstance(grantor, str) or not grantor:
            raise UnsupportedCatalog("database privilege: missing exact grantor")
        if not isinstance(grantee, str) or not grantee:
            raise UnsupportedCatalog("database privilege: missing exact grantee")
        if type(item.get("grantable")) is not bool:
            raise UnsupportedCatalog("database privilege: grantable must be a JSON boolean")
        recipient = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        grant = "GRANT " + privilege + " ON DATABASE %I TO " + recipient
        if item["grantable"]:
            grant += " WITH GRANT OPTION"
        grant += " GRANTED BY %I"
        statements.append(
            "DO $kp2dbgrant$ BEGIN EXECUTE format("
            + literal(grant) + ", current_database(), " + literal(grantor)
            + "); END $kp2dbgrant$;"
        )

    for item in by_kind.get("privilege", []):
        if item.get("object_type") not in ("database", "schema"):
            statements.append(render_object_privilege(item))

    # Event triggers are database-wide and require a superuser owner.
    # Create them after their functions and ordinary schema objects exist.
    routines_by_identity = {
        (obj.get("schema"), obj.get("name"), obj.get("identity_args")): obj
        for obj in by_kind["routine"]
    }
    event_trigger_names = set()
    for event in sorted(by_kind["event_trigger"], key=lambda x: x.get("name", "")):
        name = event.get("name")
        trigger_event = event.get("event")
        owner = event.get("owner")
        function_schema = event.get("function_schema")
        function_name = event.get("function_name")
        function_args = event.get("function_identity_args")
        enabled = event.get("enabled")
        tags = event.get("tags")
        if not isinstance(name, str) or not name or name in event_trigger_names:
            raise UnsupportedCatalog("event trigger: missing or duplicate name")
        event_trigger_names.add(name)
        if trigger_event not in {"ddl_command_start", "ddl_command_end", "sql_drop", "table_rewrite"}:
            raise UnsupportedCatalog(f"event trigger {name}: unsupported event {trigger_event!r}")
        if not isinstance(owner, str) or not owner:
            raise UnsupportedCatalog(f"event trigger {name}: missing owner")
        owner_role = role_by_name.get(owner)
        if owner_role is None or owner_role.get("superuser") is not True:
            raise UnsupportedCatalog(f"event trigger {name}: owner {owner!r} is not a captured superuser")
        if not isinstance(function_schema, str) or not function_schema or not isinstance(function_name, str) or not function_name:
            raise UnsupportedCatalog(f"event trigger {name}: function identity is incomplete")
        if function_args != "":
            raise UnsupportedCatalog(f"event trigger {name}: trigger function must have no arguments")
        function = routines_by_identity.get((function_schema, function_name, ""))
        if function is None:
            raise UnsupportedCatalog(f"event trigger {name}: referenced function is not captured")
        expected_function_identity = routine_identity(f"{function_schema}.{function_name}()")
        event_edges = [
            edge for edge in dependency_plan.ordering_edges
            if edge["object_type"] == "event trigger"
            and edge.get("object_name") == name
        ]
        if len(event_edges) != 1:
            raise UnsupportedCatalog(
                f"event trigger {name}: exactly one captured function dependency is required"
            )
        dependency_function_identity = routine_identity(event_edges[0]["referenced_identity"])
        if dependency_function_identity.startswith("function "):
            dependency_function_identity = dependency_function_identity[len("function "):]
        if (event_edges[0]["referenced_type"] != "function"
                or dependency_function_identity != expected_function_identity):
            raise UnsupportedCatalog(
                f"event trigger {name}: captured pg_depend function edge differs from event trigger function"
            )
        if function.get("return_type") != "event_trigger" or function.get("routine_kind") != "f":
            raise UnsupportedCatalog(f"event trigger {name}: referenced routine is not an event_trigger function")
        if enabled not in {"O", "D", "R", "A"}:
            raise UnsupportedCatalog(f"event trigger {name}: invalid enabled state {enabled!r}")
        if tags is not None:
            if trigger_event not in {"ddl_command_start", "ddl_command_end"}:
                raise UnsupportedCatalog(f"event trigger {name}: WHEN TAG is not valid for {trigger_event}")
            if not isinstance(tags, list) or not tags or any(not isinstance(tag, str) or not tag for tag in tags):
                raise UnsupportedCatalog(f"event trigger {name}: tags must be null or a non-empty string array")
            if len(set(tags)) != len(tags):
                raise UnsupportedCatalog(f"event trigger {name}: duplicate event tags")
            tags = sorted(tags)
        create = f"CREATE EVENT TRIGGER {ident(name)} ON {trigger_event}"
        if tags is not None:
            create += " WHEN TAG IN (" + ", ".join(literal(tag) for tag in tags) + ")"
            tags_sql = "ARRAY[" + ", ".join(literal(tag) for tag in tags) + "]::text[]"
        else:
            tags_sql = "NULL::text[]"
        create += f" EXECUTE FUNCTION {qname(function_schema, function_name)}()"
        reconcile = (
            "DO $kp2event$ DECLARE actual_event text; actual_tags text[]; "
            "actual_owner text; actual_function_schema text; actual_function_name text; "
            "actual_function_args text; needs_create boolean := true; BEGIN "
            "SELECT e.evtevent,e.evttags,pg_get_userbyid(e.evtowner),pn.nspname,p.proname,"
            "pg_get_function_identity_arguments(p.oid) "
            "INTO actual_event,actual_tags,actual_owner,actual_function_schema,actual_function_name,actual_function_args "
            "FROM pg_event_trigger e JOIN pg_proc p ON p.oid=e.evtfoid "
            "JOIN pg_namespace pn ON pn.oid=p.pronamespace WHERE e.evtname=" + literal(name) + "; "
            "IF FOUND THEN "
            "IF actual_event IS DISTINCT FROM " + literal(trigger_event) +
            " OR actual_tags IS DISTINCT FROM " + tags_sql +
            " OR actual_owner IS DISTINCT FROM " + literal(owner) +
            " OR actual_function_schema IS DISTINCT FROM " + literal(function_schema) +
            " OR actual_function_name IS DISTINCT FROM " + literal(function_name) +
            " OR actual_function_args IS DISTINCT FROM " + literal(function_args) +
            " THEN EXECUTE format('DROP EVENT TRIGGER %I'," + literal(name) + "); "
            "ELSE needs_create := false; END IF; END IF; "
            "IF needs_create THEN EXECUTE " + literal(create) + "; END IF; "
            "SELECT e.evtevent,e.evttags,pg_get_userbyid(e.evtowner),pn.nspname,p.proname,"
            "pg_get_function_identity_arguments(p.oid) "
            "INTO actual_event,actual_tags,actual_owner,actual_function_schema,actual_function_name,actual_function_args "
            "FROM pg_event_trigger e JOIN pg_proc p ON p.oid=e.evtfoid "
            "JOIN pg_namespace pn ON pn.oid=p.pronamespace WHERE e.evtname=" + literal(name) + "; "
            "IF NOT FOUND OR actual_event IS DISTINCT FROM " + literal(trigger_event) +
            " OR actual_tags IS DISTINCT FROM " + tags_sql +
            " OR actual_owner IS DISTINCT FROM " + literal(owner) +
            " OR actual_function_schema IS DISTINCT FROM " + literal(function_schema) +
            " OR actual_function_name IS DISTINCT FROM " + literal(function_name) +
            " OR actual_function_args IS DISTINCT FROM " + literal(function_args) +
            " THEN RAISE EXCEPTION 'event trigger " + name +
            " differs from captured event/function/tags/owner'; END IF; END $kp2event$;"
        )
        append_owned(reconcile, owner, f"event trigger {name}")
        mode = {"O": "ENABLE", "D": "DISABLE", "R": "ENABLE REPLICA", "A": "ENABLE ALWAYS"}[enabled]
        append_owned(f"ALTER EVENT TRIGGER {ident(name)} {mode}", owner, f"event trigger state {name}")

    # Dependency rows are metadata, never executable SQL. The phase gate above
    # proves that every normal/extension edge is compatible with the emitted
    # SQL phases; same-phase object families use the dependency DAG for ordering.
    # Automatic and internal edges are applied by their owning object statements.
    dependency_evidence = [
        "-- KP2-DEPENDENCY-SCHEDULER global_graph_order=passed",
        "-- KP2-EXECUTION-ENVELOPES roles=-3 memberships=-2 schemas=-1 "
        "catalog_objects=1 attachments=2 default_acl=2 parameter_acl=3 "
        "object_acl=3 event_triggers=4"
    ]
    for phase, edges in (
        ("extension_prerequisite", dependency_plan.prerequisite_edges),
        ("normal_ordering", dependency_plan.ordering_edges),
        ("automatic_attachment", dependency_plan.automatic_edges),
        ("internal_relationship", dependency_plan.internal_edges),
    ):
        for edge in edges:
            dependency_evidence.append(
                "-- KP2-DEPENDENCY " + phase + " "
                + json.dumps(edge, sort_keys=True, separators=(",", ":"))
            )
    for position, identity in enumerate(dependency_plan.topological_order, 1):
        dependency_evidence.append(
            "-- KP2-DEPENDENCY-ORDER "
            + str(position) + " "
            + json.dumps(identity, ensure_ascii=False)
        )
    for position, identity in enumerate(execution_order, 1):
        dependency_evidence.append(
            "-- KP2-EXECUTION-ORDER "
            + str(position) + " "
            + json.dumps(identity, ensure_ascii=False)
        )
    # Global graph-ranked statement scheduler. Bootstrap prerequisites are
    # emitted first, executable catalog objects follow the combined dependency
    # DAG across object families, attachment/state statements follow their
    # owning objects, and ACLs are applied last.
    def scheduled_key(statement: str, original_index: int) -> tuple[int, int, int, int]:
        label = None
        if statement.startswith("-- KP2-SCHEDULE "):
            marker, _, statement = statement.partition("\n")
            try:
                label = json.loads(marker[len("-- KP2-SCHEDULE "):])
            except Exception as exc:
                raise UnsupportedCatalog(f"invalid internal statement schedule marker: {exc}") from exc

        def relation_effective_rank(schema: str, name: str) -> int:
            relation_identity = normalize_identity(f"{schema}.{name}")
            candidates = [topological_rank.get(relation_identity)]
            # CREATE TABLE is atomic with respect to its columns. Its effective
            # execution rank must include prerequisites of every column, not
            # only the columns referenced by a dependent view.
            for column in by_kind["column"]:
                if column.get("schema") == schema and column.get("relation") == name:
                    column_identity = normalize_identity(
                        f"{column['schema']}.{column['relation']}.{column['name']}"
                    )
                    candidates.append(topological_rank.get(column_identity))
            found = [value for value in candidates if value is not None]
            return max(found) if found else 10**9

        def rank(identity: str) -> int:
            normalized = normalize_identity(identity)
            candidates = [
                topological_rank.get(normalized),
                topological_rank.get(routine_identity(normalized)),
                topological_rank.get("extension " + normalized),
                topological_rank.get("access method " + normalized),
                topological_rank.get("event trigger " + normalized),
                topological_rank.get("schema " + normalized),
            ]
            for relation in by_kind["relation"]:
                relation_identity = normalize_identity(f"{relation['schema']}.{relation['name']}")
                if relation_identity == normalized:
                    candidates.append(relation_effective_rank(relation["schema"], relation["name"]))
            # A view depends on the executable table DDL, not merely on the
            # subset of table columns named in its query. If another column's
            # type/function prerequisite delays the atomic CREATE TABLE, delay
            # the view too.
            for edge in dependency_plan.ordering_edges:
                if (edge.get("object_type") in {"view", "materialized view"}
                        and normalize_identity(edge.get("object_identity", "")) == normalized
                        and edge.get("referenced_type") in {"table", "table column"}):
                    schema = edge.get("referenced_schema")
                    name = edge.get("referenced_name")
                    if isinstance(schema, str) and isinstance(name, str):
                        candidates.append(relation_effective_rank(schema, name))
            found = [value for value in candidates if value is not None]
            return max(found) if found else 10**9

        def key(group: int, identity_rank: int, fallback_phase: int) -> tuple[int, int, int, int]:
            return (group, identity_rank, fallback_phase, original_index)

        if label is not None:
            if label.startswith("event trigger suspension "):
                return key(-2, 0, 1)
            if label.startswith("schema privilege "):
                return key(0, rank(label[len("schema privilege "):]), 15)
            if label.startswith("schema "):
                return key(-1, rank(label[len("schema "):]), 10)
            if label.startswith("extension check "):
                return key(1, rank(label[len("extension check "):]), 21)
            if label.startswith("extension member "):
                member_identity = label[len("extension member "):]
                provider = extension_member_provider_by_identity.get(member_identity)
                if provider is None:
                    raise UnsupportedCatalog(
                        f"extension member {member_identity!r} has no captured provider mapping"
                    )
                provider_rank = rank(provider)
                if provider_rank == 10**9:
                    raise UnsupportedCatalog(
                        f"extension member {member_identity!r}: provider extension {provider!r} "
                        "has no executable dependency rank"
                    )
                return key(1, provider_rank, 22)
            if label.startswith("extension "):
                return key(1, rank(label[len("extension "):]), 20)
            if label in extension_member_languages:
                provider = extension_member_languages[label]
                provider_rank = rank(provider)
                if provider_rank == 10**9:
                    raise UnsupportedCatalog(
                        f"extension language {label!r}: provider extension {provider!r} "
                        "has no executable dependency rank"
                    )
                return key(1, provider_rank, 22)
            if label.startswith("access method "):
                method_name = label[len("access method "):]
                provider = extension_member_access_methods.get(method_name)
                if provider is not None:
                    provider_rank = rank(provider)
                    if provider_rank == 10**9:
                        raise UnsupportedCatalog(
                            f"extension-owned access method {method_name!r}: "
                            f"provider extension {provider!r} has no executable dependency rank"
                        )
                    return key(1, provider_rank, 25)
                return key(1, rank(method_name), 25)
            if label.startswith(("enum ", "domain ", "composite type ")):
                quoted_identity = (
                    label[len("composite type "):]
                    if label.startswith("composite type ")
                    else label.split(" ", 1)[1]
                )
                type_record = next(
                    (item for item in by_kind["type"]
                     if qname(item["schema"], item["name"]) == quoted_identity),
                    None,
                )
                if type_record is None:
                    raise UnsupportedCatalog(
                        f"type statement {quoted_identity!r} has no captured type record"
                    )
                identity = f"{type_record['schema']}.{type_record['name']}"
                phase = 45 if label.startswith("domain ") and normalize_identity(identity) in deferred_domain_identities else 30
                return key(1, rank(identity), phase)
            if label.startswith(("sequence ownership ", "identity sequence ")):
                return key(2, rank(label.split(" ", 2)[-1]), 41)
            if label.startswith("sequence "):
                sequence_identity = label[len("sequence "):]
                sequence_record = next(
                    (item for item in by_kind["sequence"]
                     if qname(item["schema"], item["name"]) == sequence_identity),
                    None,
                )
                sequence_rank = rank(f"{sequence_record['schema']}.{sequence_record['name']}") if sequence_record else rank(sequence_identity)
                owned_by = sequence_record.get("owned_by") if sequence_record else None
                if owned_by and owned_by.get("dependency_type") == "a":
                    owner_schema = owned_by.get("schema")
                    owner_table = owned_by.get("table")
                    if not isinstance(owner_schema, str) or not isinstance(owner_table, str):
                        raise UnsupportedCatalog(
                            f"sequence {sequence_identity}: serial ownership has no captured table identity"
                        )
                    owner_rank = relation_effective_rank(owner_schema, owner_table)
                    if owner_rank < 10**9:
                        # Serial sequences are referenced by the table's column
                        # DEFAULT and must exist before CREATE TABLE. Their
                        # OWNED BY clause is emitted separately after the table.
                        sequence_rank = min(sequence_rank, owner_rank - 1)
                return key(1, sequence_rank, 35)
            if label.startswith("partition "):
                return key(1, rank(label[len("partition "):]), 40)
            if label.startswith("relation "):
                return key(1, rank(label[len("relation "):]), 40)
            if label.startswith("routine "):
                return key(1, rank(label[len("routine "):]), 45)
            if label.startswith("constraint "):
                constraint_key = label[len("constraint "):]
                obj = next((x for x in by_kind["constraint"]
                    if f"{x['schema']}.{x['relation']}.{x['name']}" == constraint_key), None)
                candidates = []
                if obj is not None:
                    candidates.append(f"{obj['name']} on {obj['schema']}.{obj['relation']}")
                    # Constraints are emitted as ALTER TABLE statements. They
                    # cannot precede the owning table's atomic CREATE TABLE,
                    # including prerequisites of any of its columns.
                    candidates.append(f"{obj['schema']}.{obj['relation']}")
                    if obj.get("type") in ("p", "u"):
                        candidates.append(f"{obj['schema']}.{obj['name']}")
                candidate_ranks = [rank(x) for x in candidates]
                known_ranks = [value for value in candidate_ranks if value < 10**9]
                return key(1, max(known_ranks, default=10**9), 50)
            if label.startswith("materialized view "):
                return key(1, rank(label[len("materialized view "):]), 60)
            if label.startswith("view "):
                return key(1, rank(label[len("view "):]), 60)
            if label.startswith("index "):
                index_identity = label[len("index "):]
                index_record = next(
                    (item for item in by_kind["index"]
                     if normalize_identity(f"{item.get('schema')}.{item.get('name')}") == normalize_identity(index_identity)),
                    None,
                )
                index_rank = rank(index_identity)
                if index_record is not None:
                    index_rank = max(
                        index_rank,
                        relation_effective_rank(index_record["schema"], index_record["table"]),
                    )
                return key(1, index_rank, 65)
            if label.startswith("policy "):
                parts = label[len("policy "):].split(".")
                return key(2, rank(".".join(parts[:2])) if len(parts) >= 2 else 10**9, 70)
            if label.startswith("trigger state "):
                parts = label[len("trigger state "):].split(".")
                return key(2, rank(".".join(parts[:2])) if len(parts) >= 2 else 10**9, 71)
            if label.startswith("comment "):
                return key(2, rank(label[len("comment "):]), 85)
            if label.startswith("trigger "):
                parts = label[len("trigger "):].split(".")
                return key(2, rank(".".join(parts[:2])) if len(parts) >= 2 else 10**9, 70)
            if label.startswith("parameter ACL "):
                return key(3, 0, 90)
            # Install event triggers only after all other DDL and ACLs so
            # their source-side hooks cannot observe or mutate the restore.
            if label.startswith("event trigger state "):
                return key(4, rank(label[len("event trigger state "):]), 100)
            if label.startswith("event trigger "):
                return key(4, rank(label[len("event trigger "):]), 100)
            raise UnsupportedCatalog(f"unknown internal statement schedule label {label!r}")

        sql = statement.lstrip()
        if sql.startswith("DO $kp2eventset$") or sql.startswith("DO $kp2eventdisable$"):
            return key(-2, 0, 1)
        if sql.startswith(("CREATE ROLE ", "ALTER ROLE ", "DO $kp2$", "DO $kp2managedrole$")):
            return key(-3, 0, 0)
        if sql.startswith("GRANT ") and " WITH ADMIN " in sql:
            return key(-2, 0, 5)
        if "ALTER DEFAULT PRIVILEGES " in sql:
            return key(2, 10**9, 95)
        if sql.startswith("DO $kp2ext$"):
            return key(1, 10**9, 21)
        if sql.startswith("ALTER TABLE ") and (" ENABLE ROW LEVEL SECURITY" in sql or " FORCE ROW LEVEL SECURITY" in sql):
            return key(2, 10**9, 41)
        if sql.startswith("SET ROLE ") and " GRANT " in sql:
            return key(3, 10**9, 90)
        return key(3, 10**9, 85)

    statements = [
        statement for _, statement in sorted(
            enumerate(statements), key=lambda pair: scheduled_key(pair[1], pair[0])
        )
    ]
    header = "-- Generated fail-closed DDL; review before execution.\n"
    body = "\n\n".join(statements)
    dependency_evidence.append("-- KP2-DEPENDENCY-PHASE-CHECK passed")
    evidence = "\n".join(dependency_evidence)
    # Execute as one transaction so a failed restore cannot leave event triggers
    # suspended or a partially installed extension/schema behind.
    return header + "BEGIN;\n\n" + body + ("\n" if body else "") + evidence + "\nCOMMIT;\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        sql = render(load_snapshot(args.input))
        args.output.write_text(sql)
        print(f"ddl_statements={sql.count(';')}")
        print(f"output={args.output}")
        return 0
    except UnsupportedCatalog as exc:
        print(f"DDL generation refused: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
