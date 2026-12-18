#!/usr/bin/env python3
"""Fail-closed, dependency-ordered PostgreSQL DDL renderer.

This renderer intentionally supports a narrow object set. It refuses to emit
partial DDL when it sees an object family or privilege state it cannot preserve.
It never connects to a database and never emits role credentials.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import defaultdict
from pathlib import Path

SUPPORTED_KINDS = {
    "schema", "type", "sequence", "relation", "column", "constraint",
    "index", "routine", "trigger", "policy", "role", "role_membership", "privilege", "dependency", "default_acl", "default_privilege", "database_acl", "database_privilege",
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


def render_roles(roles: list[dict], memberships: list[dict]) -> list[str]:
    statements: list[str] = []
    known = {r.get("name") for r in roles}
    if None in known or "" in known:
        raise UnsupportedCatalog("role record has an empty name")
    for role in sorted(roles, key=lambda x: x["name"]):
        name = role["name"]
        connection_limit = role.get("connection_limit", -1)
        settings = role.get("settings") or []
        if not isinstance(connection_limit, int) or not isinstance(settings, list):
            raise UnsupportedCatalog(f"role {name}: malformed connection_limit or settings")
        if any(not isinstance(setting, str) or "=" not in setting or not setting.split("=",1)[0] for setting in settings):
            raise UnsupportedCatalog(f"role {name}: malformed role setting record")
        settings_sql = "ARRAY[" + ", ".join(literal(setting) for setting in settings) + "]::text[]" if settings else "ARRAY[]::text[]"
        attrs = {
            "rolsuper": bool(role.get("superuser")),
            "rolinherit": bool(role.get("inherit", True)),
            "rolcreaterole": bool(role.get("create_role")),
            "rolcreatedb": bool(role.get("create_database")),
            "rolcanlogin": bool(role.get("can_login")),
            "rolreplication": bool(role.get("replication")),
            "rolbypassrls": bool(role.get("bypass_rls")),
        }
        preexisting = bool(role.get("preexisting", name.startswith("pg_")))
        safe_create = (not preexisting and connection_limit == -1 and not settings
                       and not any(attrs[k] for k in ("rolsuper","rolcreaterole","rolcreatedb","rolcanlogin","rolreplication","rolbypassrls")))
        options = " ".join([
            "SUPERUSER" if attrs["rolsuper"] else "NOSUPERUSER",
            "INHERIT" if attrs["rolinherit"] else "NOINHERIT",
            "CREATEROLE" if attrs["rolcreaterole"] else "NOCREATEROLE",
            "CREATEDB" if attrs["rolcreatedb"] else "NOCREATEDB",
            "LOGIN" if attrs["rolcanlogin"] else "NOLOGIN",
            "REPLICATION" if attrs["rolreplication"] else "NOREPLICATION",
            "BYPASSRLS" if attrs["rolbypassrls"] else "NOBYPASSRLS",
        ])
        if safe_create:
            statements.append(
                "DO $kp_role$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname="
                + literal(name) + ") THEN CREATE ROLE " + ident(name) + " " + options
                + " CONNECTION LIMIT -1; END IF; END $kp_role$;"
            )
        checks = " AND ".join(f"{k} IS {'TRUE' if v else 'FALSE'}" for k,v in attrs.items())
        checks += f" AND rolconnlimit = {connection_limit}"
        checks += f" AND COALESCE(rolconfig, ARRAY[]::text[]) = {settings_sql}"
        statements.append(
            "DO $kp_role_check$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname="
            + literal(name) + " AND " + checks + ") THEN RAISE EXCEPTION "
            + literal("required role or role attributes mismatch: " + name)
            + "; END IF; END $kp_role_check$;"
        )
    superusers = {r.get("name") for r in roles if r.get("superuser")}
    pending = []
    for m in memberships:
        granted, member, grantor = m.get("granted_role"), m.get("member"), m.get("grantor")
        if not all(isinstance(x,str) and x for x in (granted,member,grantor)):
            raise UnsupportedCatalog("role membership missing granted_role, member, or grantor")
        if not {granted,member,grantor}.issubset(known):
            raise UnsupportedCatalog(f"role membership {granted} -> {member}: referenced role missing")
        opts = (["ADMIN OPTION"] if m.get("admin_option") else [])
        opts += ["INHERIT " + ("TRUE" if m.get("inherit_option",True) else "FALSE"),
                 "SET " + ("TRUE" if m.get("set_option",True) else "FALSE")]
        pending.append((m, f"SET ROLE {ident(grantor)}; GRANT {ident(granted)} TO {ident(member)} WITH {', '.join(opts)} GRANTED BY {ident(grantor)}; RESET ROLE;"))
    ordered_memberships = []
    while pending:
        ready = []
        for m, sql in pending:
            grantor = m["grantor"]
            if grantor in superusers:
                ready.append((m, sql))
                continue
            parent = next((candidate for candidate in memberships
                           if candidate.get("granted_role") == m.get("granted_role")
                           and candidate.get("member") == grantor
                           and candidate.get("admin_option") is True), None)
            if parent is None:
                raise UnsupportedCatalog(
                    f"role membership {m['granted_role']} -> {m['member']}: "
                    f"grantor {grantor!r} lacks a captured ADMIN OPTION predecessor"
                )
            if parent not in [candidate for candidate, _ in pending]:
                ready.append((m, sql))
        if not ready:
            raise UnsupportedCatalog("role membership grantor chain contains a cycle or unresolved predecessor")
        for item in ready:
            if item in pending:
                pending.remove(item)
                ordered_memberships.append(item[1])
    statements.extend(ordered_memberships)
    return statements


def render_owners(by_kind: dict[str, list[dict]]) -> list[str]:
    roles = {r.get("name") for r in by_kind.get("role", [])}
    out = []
    for kind in ("schema","type","relation","sequence"):
        for obj in sorted(by_kind.get(kind,[]), key=lambda x:(x.get("schema",""),x.get("name",""))):
            owner = obj.get("owner")
            if owner is None:
                continue
            if owner not in roles:
                raise UnsupportedCatalog(f"{kind} {obj.get('schema')}.{obj.get('name')}: owner role {owner!r} missing from snapshot")
            schema,name = obj.get("schema"),obj.get("name")
            if kind == "schema":
                out.append(f"ALTER SCHEMA {ident(name)} OWNER TO {ident(owner)};")
            elif kind == "type":
                out.append(f"ALTER TYPE {qname(schema,name)} OWNER TO {ident(owner)};")
            elif kind == "sequence":
                out.append(f"ALTER SEQUENCE {qname(schema,name)} OWNER TO {ident(owner)};")
            elif obj.get("relkind") == "v":
                out.append(f"ALTER VIEW {qname(schema,name)} OWNER TO {ident(owner)};")
            elif obj.get("relkind") in ("r","p"):
                out.append(f"ALTER TABLE {qname(schema,name)} OWNER TO {ident(owner)};")
            else:
                raise UnsupportedCatalog(f"relation {schema}.{name}: owner transfer for relkind {obj.get('relkind')!r} unsupported")
    for obj in sorted(by_kind.get("routine",[]), key=lambda x:(x.get("schema",""),x.get("name",""),x.get("identity_args",""))):
        owner = obj.get("owner")
        if owner is None:
            continue
        if owner not in roles:
            raise UnsupportedCatalog(f"routine {obj.get('schema')}.{obj.get('name')}: owner role {owner!r} missing from snapshot")
        routine_kind = obj.get("routine_kind")
        if routine_kind not in ("f","p") or not isinstance(obj.get("identity_args"),str):
            raise UnsupportedCatalog(f"routine {obj.get('schema')}.{obj.get('name')}: missing routine kind or identity arguments")
        keyword = "FUNCTION" if routine_kind == "f" else "PROCEDURE"
        out.append(f"ALTER {keyword} {qname(obj['schema'],obj['name'])}({obj['identity_args']}) OWNER TO {ident(owner)};")
    return out


def validate_acl_coverage(by_kind: dict[str, list[dict]]) -> None:
    privileges = by_kind.get("privilege", [])
    for kind in ("schema", "type", "sequence", "relation", "routine", "column"):
        for obj in by_kind.get(kind, []):
            acl = obj.get("acl")
            if acl not in (None, "{}", []):
                schema = obj.get("name") if kind == "schema" else obj.get("schema")
                name = obj.get("relation") if kind == "column" else obj.get("name")
                subobject = obj.get("name") if kind == "column" else None
                if not any(p.get("object_type") == kind and p.get("schema") == schema
                           and p.get("object_name") == name
                           and (p.get("subobject") or None) == subobject for p in privileges):
                    raise UnsupportedCatalog(f"{kind} {schema}.{name}: explicit ACL has no expanded privilege records")


def render_privileges(privileges: list[dict], by_kind: dict[str, list[dict]]) -> list[str]:
    owners: dict[tuple[str, str, str, str], str] = {}
    for kind in ("schema", "type", "sequence", "relation", "routine"):
        for obj in by_kind.get(kind, []):
            schema_key = obj.get("name", "") if kind == "schema" else obj.get("schema", "")
            owners[(kind, schema_key, obj.get("name", ""), "")] = obj.get("owner")
    for col in by_kind.get("column", []):
        rel = next((r for r in by_kind.get("relation", [])
                    if r.get("schema") == col.get("schema") and r.get("name") == col.get("relation")), None)
        if rel:
            owners[("column", col["schema"], col["relation"], col["name"])] = rel.get("owner")
    allowed = {
        "schema": {"USAGE", "CREATE"},
        "relation": {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN"},
        "sequence": {"USAGE", "SELECT", "UPDATE"},
        "column": {"SELECT", "INSERT", "UPDATE", "REFERENCES"},
        "type": {"USAGE"},
        "routine": {"EXECUTE"},
    }
    role_names = {r.get("name") for r in by_kind.get("role", [])}
    role_names = {r.get("name") for r in by_kind.get("role", [])}
    superusers = {r.get("name") for r in by_kind.get("role", []) if r.get("superuser")}
    grants: list[tuple[dict, str]] = []
    for p in privileges:
        typ, privilege = p.get("object_type"), p.get("privilege")
        if typ not in allowed or privilege not in allowed[typ]:
            raise UnsupportedCatalog(f"privilege {typ}.{privilege}: unsupported object type or privilege")
        schema, name, grantor = p.get("schema"), p.get("object_name"), p.get("grantor")
        subobject = p.get("subobject") or ""
        if not all(isinstance(x, str) and x for x in (schema, name, grantor)):
            raise UnsupportedCatalog("privilege record missing schema, object_name, or grantor")
        owner = owners.get((typ, schema, name, subobject if typ == "column" else ""))
        if owner is None:
            raise UnsupportedCatalog(f"privilege {typ} {schema}.{name}: object owner missing from snapshot")
        if grantor not in role_names:
            raise UnsupportedCatalog(f"privilege {typ} {schema}.{name}: grantor role {grantor!r} missing from snapshot")
        grantee = p.get("grantee")
        if not isinstance(grantee, str) or not grantee:
            raise UnsupportedCatalog(f"privilege {typ} {schema}.{name}: invalid grantee")
        if grantee != "PUBLIC" and grantee not in role_names:
            raise UnsupportedCatalog(f"privilege {typ} {schema}.{name}: grantee role {grantee!r} missing from snapshot")
        if grantee == "PUBLIC" and p.get("grantable"):
            raise UnsupportedCatalog("PostgreSQL does not support grant options for PUBLIC")
        if grantee == owner:
            continue
        to_sql = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        if typ == "schema":
            target, privilege_sql = f"ON SCHEMA {ident(name)}", privilege
        elif typ == "sequence":
            target, privilege_sql = f"ON SEQUENCE {qname(schema, name)}", privilege
        elif typ == "type":
            target, privilege_sql = f"ON TYPE {qname(schema, name)}", privilege
        elif typ == "routine":
            routine = next((r for r in by_kind.get("routine", [])
                            if r.get("schema") == schema and r.get("name") == name
                            and r.get("identity_args") == subobject), None)
            if routine is None or routine.get("routine_kind") not in ("f", "p"):
                raise UnsupportedCatalog(f"routine privilege {schema}.{name}: routine identity missing")
            keyword = "FUNCTION" if routine["routine_kind"] == "f" else "PROCEDURE"
            target, privilege_sql = f"ON {keyword} {qname(schema, name)}({subobject})", privilege
        else:
            relation = next((r for r in by_kind.get("relation", [])
                             if r.get("schema") == schema and r.get("name") == name), None)
            if relation is None or relation.get("relkind") not in ("r", "p", "v"):
                raise UnsupportedCatalog(f"relation privilege {schema}.{name}: target missing or unsupported")
            target = f"ON TABLE {qname(schema, name)}"
            privilege_sql = f"{privilege} ({ident(subobject)})" if typ == "column" else privilege
            if typ == "column" and not subobject:
                raise UnsupportedCatalog(f"column privilege {schema}.{name}: subobject missing")
        grant_option = " WITH GRANT OPTION" if p.get("grantable") else ""
        grants.append((p, f"SET ROLE {ident(grantor)}; GRANT {privilege_sql} {target} TO {to_sql}{grant_option} GRANTED BY {ident(grantor)}; RESET ROLE;"))

    # Build a grant-option DAG per exact object and privilege. Every delegated
    # grant must follow a grant-option ACL entry held by its grantor.
    def acl_key(p: dict) -> tuple:
        return (p.get("object_type"), p.get("schema"), p.get("object_name"),
                p.get("subobject") or "", p.get("privilege"))
    pending = list(grants)
    ordered: list[str] = []
    while pending:
        ready = []
        for row, sql in pending:
            owner = owners.get((row["object_type"], row["schema"], row["object_name"],
                                (row.get("subobject") or "") if row["object_type"] == "column" else ""))
            grantor = row["grantor"]
            if grantor == owner or grantor in superusers:
                ready.append((row, sql))
                continue
            parent = next((candidate for candidate, _ in grants
                           if candidate.get("grantee") == grantor
                           and candidate.get("grantable") is True
                           and acl_key(candidate) == acl_key(row)), None)
            if parent is None:
                raise UnsupportedCatalog(
                    f"privilege {row['object_type']} {row['schema']}.{row['object_name']}: "
                    f"grantor {grantor!r} has no matching grant-option predecessor"
                )
            if parent not in [candidate for candidate, _ in pending]:
                ready.append((row, sql))
        if not ready:
            raise UnsupportedCatalog("ACL grant-option chain contains a cycle or unresolved predecessor")
        for item in ready:
            if item in pending:
                pending.remove(item)
                ordered.append(item[1])
    return ordered


def ordered_views(relations: list[dict]) -> list[dict]:
    relation_map = {(x.get("schema"), x.get("name")): x for x in relations}
    views = {key: obj for key, obj in relation_map.items() if obj.get("relkind") == "v"}
    state: dict[tuple[str,str], int] = {}
    ordered: list[dict] = []

    def visit(key: tuple[str,str]) -> None:
        mark = state.get(key, 0)
        if mark == 1:
            raise UnsupportedCatalog(f"view dependency cycle detected at {key[0]}.{key[1]}")
        if mark == 2:
            return
        obj = views[key]
        deps = obj.get("view_dependencies")
        if not isinstance(deps, list):
            raise UnsupportedCatalog(f"view {key[0]}.{key[1]}: dependency list missing from snapshot")
        state[key] = 1
        for dep in sorted(deps, key=lambda x:(x.get("schema",""),x.get("name",""))):
            if not isinstance(dep, dict) or not isinstance(dep.get("schema"),str) or not isinstance(dep.get("name"),str):
                raise UnsupportedCatalog(f"view {key[0]}.{key[1]}: malformed dependency record")
            dep_key = (dep["schema"], dep["name"])
            target = relation_map.get(dep_key)
            if target is None:
                raise UnsupportedCatalog(f"view {key[0]}.{key[1]}: referenced relation {dep_key[0]}.{dep_key[1]} missing from snapshot")
            if target.get("relkind") == "v":
                visit(dep_key)
            elif target.get("relkind") not in ("r", "p"):
                raise UnsupportedCatalog(f"view {key[0]}.{key[1]}: referenced relkind {target.get('relkind')!r} unsupported")
        state[key] = 2
        ordered.append(obj)

    for key in sorted(views):
        visit(key)
    return ordered


def render_database_privileges(by_kind: dict[str, list[dict]]) -> list[str]:
    role_names = {r.get("name") for r in by_kind.get("role", [])}
    superusers = {r.get("name") for r in by_kind.get("role", []) if r.get("superuser")}
    raw = by_kind.get("database_acl", [])
    expanded = by_kind.get("database_privilege", [])
    if len(raw) != 1:
        raise UnsupportedCatalog(f"expected one current database ACL record, found {len(raw)}")
    db = raw[0]
    database, owner = db.get("name"), db.get("owner")
    if not isinstance(database, str) or not database or owner not in role_names:
        raise UnsupportedCatalog("database ACL record has missing database name or owner role")
    if not isinstance(db.get("acl"), str):
        raise UnsupportedCatalog(f"database {database}: raw ACL missing")
    for p in expanded:
        if p.get("database") != database or p.get("owner") != owner:
            raise UnsupportedCatalog("database privilege record does not match current database ACL owner/name")
    if not expanded:
        raise UnsupportedCatalog(f"database {database}: expanded ACL entries missing")
    valid = {"CONNECT", "CREATE", "TEMPORARY"}
    grants = []
    for p in expanded:
        grantor, grantee, privilege = p.get("grantor"), p.get("grantee"), p.get("privilege")
        if grantor not in role_names:
            raise UnsupportedCatalog(f"database ACL grantor {grantor!r} missing from snapshot")
        if privilege not in valid:
            raise UnsupportedCatalog(f"database privilege {privilege!r} unsupported")
        if not isinstance(grantee, str) or not grantee:
            raise UnsupportedCatalog("database ACL grantee missing")
        if grantee != "PUBLIC" and grantee not in role_names:
            raise UnsupportedCatalog(f"database ACL grantee role {grantee!r} missing from snapshot")
        if grantee == "PUBLIC" and p.get("grantable"):
            raise UnsupportedCatalog("PostgreSQL does not support database grant options for PUBLIC")
        if grantee == owner:
            continue
        to_sql = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        grant_option = " WITH GRANT OPTION" if p.get("grantable") else ""
        command = f"GRANT {privilege} ON DATABASE %I TO {to_sql}{grant_option} GRANTED BY {ident(grantor)}"
        statements = (
            f"SET ROLE {ident(grantor)}; "
            f"DO $kp_database_acl$ BEGIN EXECUTE format({literal(command)}, current_database()); END $kp_database_acl$; "
            "RESET ROLE;"
        )
        grants.append((p, statements))
    pending = list(grants)
    ordered = []
    while pending:
        ready = []
        for p, sql in pending:
            grantor = p["grantor"]
            if grantor == owner or grantor in superusers:
                ready.append((p, sql))
                continue
            parent = next((x for x, _ in grants if x.get("database") == database
                           and x.get("privilege") == p.get("privilege")
                           and x.get("grantee") == grantor and x.get("grantable") is True), None)
            if parent is None:
                raise UnsupportedCatalog(
                    f"database privilege {p.get('privilege')}: grantor {grantor!r} lacks a matching grant-option predecessor"
                )
            if parent not in [candidate for candidate, _ in pending]:
                ready.append((p, sql))
        if not ready:
            raise UnsupportedCatalog("database ACL grantor chain contains a cycle or unresolved predecessor")
        for item in ready:
            if item in pending:
                pending.remove(item)
                ordered.append(item[1])
    return ordered


def render_default_privileges(by_kind: dict[str, list[dict]]) -> list[str]:
    role_names = {r.get("name") for r in by_kind.get("role", [])}
    valid = {
        "TABLES": {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE", "REFERENCES", "TRIGGER", "MAINTAIN"},
        "SEQUENCES": {"USAGE", "SELECT", "UPDATE"},
        "FUNCTIONS": {"EXECUTE"},
        "TYPES": {"USAGE"},
        "SCHEMAS": {"USAGE", "CREATE"},
    }
    raw = by_kind.get("default_acl", [])
    expanded = by_kind.get("default_privilege", [])
    for acl in raw:
        if acl.get("acl") in (None, "{}", []):
            continue
        owner, schema, objtype = acl.get("owner"), acl.get("schema"), acl.get("object_type")
        mapped = {"r":"TABLES","S":"SEQUENCES","f":"FUNCTIONS","T":"TYPES","n":"SCHEMAS"}.get(objtype)
        if not any(p.get("owner") == owner and p.get("schema") == schema
                   and p.get("object_type") == mapped for p in expanded):
            raise UnsupportedCatalog(f"default ACL for role {owner!r}, schema {schema!r}, class {objtype!r}: expanded entries missing")
    statements = []
    for p in sorted(expanded, key=lambda x:(x.get("owner") or "",x.get("schema") or "",x.get("object_type") or "",
                                             x.get("grantee") or "",x.get("privilege") or "")):
        owner, grantor, grantee = p.get("owner"), p.get("grantor"), p.get("grantee")
        schema, objtype, privilege = p.get("schema"), p.get("object_type"), p.get("privilege")
        if owner not in role_names or grantor != owner:
            raise UnsupportedCatalog(f"default ACL grantor {grantor!r} does not match captured creator role {owner!r}")
        if objtype not in valid or privilege not in valid[objtype]:
            raise UnsupportedCatalog(f"default ACL object/privilege {objtype!r}.{privilege!r} unsupported")
        if grantee != "PUBLIC" and grantee not in role_names:
            raise UnsupportedCatalog(f"default ACL grantee role {grantee!r} missing from snapshot")
        if grantee == "PUBLIC" and p.get("grantable"):
            raise UnsupportedCatalog("PostgreSQL does not support default grant options for PUBLIC")
        if grantee == owner:
            continue
        if objtype == "SCHEMAS" and schema is not None:
            raise UnsupportedCatalog("schema default privileges cannot be scoped IN SCHEMA")
        if schema is not None and (not isinstance(schema, str) or not schema):
            raise UnsupportedCatalog("default ACL schema name malformed")
        prefix = f"ALTER DEFAULT PRIVILEGES FOR ROLE {ident(owner)}"
        if schema is not None:
            prefix += f" IN SCHEMA {ident(schema)}"
        to_sql = "PUBLIC" if grantee == "PUBLIC" else ident(grantee)
        grant_option = " WITH GRANT OPTION" if p.get("grantable") else ""
        statements.append(
            f"SET ROLE {ident(owner)}; {prefix} GRANT {privilege} ON {objtype} TO {to_sql}{grant_option}; RESET ROLE;"
        )
    return statements


def validate_dependencies(by_kind: dict[str, list[dict]]) -> None:
    # These catalog edges are represented by the renderer's explicit object order:
    # types/sequences -> tables -> constraints/indexes -> views -> routines/triggers.
    supported = {
        ("table", "schema", "n"),
        ("view", "schema", "n"),
        ("sequence", "schema", "n"),
        ("type", "schema", "n"),
        ("function", "schema", "n"),
        ("table column", "type", "n"),
        ("sequence", "table column", "a"),
        ("index", "table column", "a"),
        ("index", "table constraint", "i"),
        ("table constraint", "table column", "a"),
        ("table constraint", "table column", "n"),
        ("type", "table", "i"),
        ("type", "view", "i"),
        ("type", "type", "i"),
        ("view", "table", "n"),
        ("view", "view", "n"),
        ("policy", "table", "a"),
        ("policy", "table column", "n"),
        ("default value", "table column", "a"),
        ("default value", "sequence", "n"),
        ("trigger", "table", "a"),
        ("trigger", "function", "n"),
    }
    schemas = {x.get("name") for x in by_kind.get("schema", [])}
    for dep in by_kind.get("dependency", []):
        obj_type, ref_type, dep_type = dep.get("object_type"), dep.get("referenced_type"), dep.get("dependency_type")
        if (obj_type, ref_type, dep_type) not in supported:
            raise UnsupportedCatalog(
                f"dependency {obj_type!r} -> {ref_type!r} ({dep_type!r}) is not reconstructed"
            )
        obj_schema = dep.get("object_schema")
        ref_schema = dep.get("referenced_schema")
        if not isinstance(obj_schema, str):
            raise UnsupportedCatalog(f"dependency {obj_type}: owning schema is missing")
        # Dependencies wholly inside an excluded Supabase platform schema are
        # retained in the evidence snapshot but are outside this replay scope.
        if obj_schema not in schemas and (ref_schema is None or ref_schema not in schemas):
            continue
        if obj_schema not in schemas:
            raise UnsupportedCatalog(
                f"external dependent {obj_schema}.{dep.get('object_identity')} references "
                f"captured object {ref_schema}.{dep.get('referenced_identity')}; dependent object is not reconstructed"
            )
        if ref_schema is not None and ref_schema not in schemas and ref_schema != "pg_catalog":
            raise UnsupportedCatalog(
                f"dependency {obj_type} -> {ref_type}: external referenced schema {ref_schema!r} is not preflighted"
            )
        if not isinstance(dep.get("object_identity"), str) or not dep["object_identity"]:
            raise UnsupportedCatalog("dependency record has no object_identity")
        if not isinstance(dep.get("referenced_identity"), str) or not dep["referenced_identity"]:
            raise UnsupportedCatalog("dependency record has no referenced_identity")
        if ref_type == "schema":
            if dep.get("referenced_name") not in schemas:
                raise UnsupportedCatalog(f"dependency references uncaptured schema {dep.get('referenced_name')!r}")
        elif ref_type in ("table", "view"):
            target = next((r for r in by_kind.get("relation", [])
                           if r.get("schema") == ref_schema and r.get("name") == dep.get("referenced_name")), None)
            if target is None or (ref_type == "view" and target.get("relkind") != "v"):
                raise UnsupportedCatalog(f"dependency references uncaptured {ref_type} {ref_schema}.{dep.get('referenced_name')}")
        elif ref_type == "table column":
            table_name = dep.get("referenced_name")
            identity = dep["referenced_identity"]
            if identity.startswith("column ") and " of table " in identity:
                column_name = identity.split("column ",1)[1].split(" of table ",1)[0]
            else:
                column_name = identity.rsplit(".",1)[-1]
            table = (ref_schema, table_name)
            if not any(r.get("schema") == ref_schema and r.get("name") == table_name for r in by_kind.get("relation", [])):
                raise UnsupportedCatalog(f"dependency references uncaptured table {ref_schema}.{table_name}")
            if not any(x.get("schema") == ref_schema and x.get("relation") == table_name and x.get("name") == column_name
                       for x in by_kind.get("column", [])):
                raise UnsupportedCatalog(f"dependency references uncaptured column {ref_schema}.{table_name}.{column_name}")
        elif ref_type == "type" and ref_schema != "pg_catalog":
            explicit_type = any(t.get("schema") == ref_schema and t.get("name") == dep.get("referenced_name")
                                for t in by_kind.get("type", []))
            implicit_row_type = any(r.get("schema") == ref_schema and r.get("name") == dep.get("referenced_name")
                                    for r in by_kind.get("relation", []))
            if not explicit_type and not implicit_row_type:
                raise UnsupportedCatalog(f"dependency references uncaptured type {ref_schema}.{dep.get('referenced_name')}")
        elif ref_type == "sequence":
            if not any(s.get("schema") == ref_schema and s.get("name") == dep.get("referenced_name")
                       for s in by_kind.get("sequence", [])):
                raise UnsupportedCatalog(f"dependency references uncaptured sequence {ref_schema}.{dep.get('referenced_name')}")


def render(records: list[dict]) -> str:
    by_kind: dict[str, list[dict]] = defaultdict(list)
    for item in records:
        kind = item["kind"]
        if kind not in SUPPORTED_KINDS:
            raise UnsupportedCatalog(f"unsupported catalog kind '{kind}'")
        by_kind[kind].append(item)

    # Default ACLs, database ACLs, event triggers, and extensions remain fail-closed.
    for kind in ("event_trigger", "extension"):
        if by_kind.get(kind):
            raise UnsupportedCatalog(f"unsupported catalog kind '{kind}'")

    validate_acl_coverage(by_kind)
    validate_dependencies(by_kind)
    statements: list[str] = []
    statements.extend(render_roles(by_kind.get("role", []), by_kind.get("role_membership", [])))
    schemas = sorted(by_kind["schema"], key=lambda x: x["name"])
    for obj in schemas:
        statements.append(f"CREATE SCHEMA {ident(obj['name'])};")

    # Enum and domain types are currently supported; all other type kinds fail.
    for obj in sorted(by_kind["type"], key=lambda x: (x["schema"], x["name"])):
        name = qname(obj["schema"], obj["name"])
        if obj.get("type_kind") == "e":
            labels = obj.get("definition")
            if not isinstance(labels, list) or not labels:
                raise UnsupportedCatalog(f"enum {name}: missing labels")
            statements.append(f"CREATE TYPE {name} AS ENUM ({', '.join(literal(x) for x in labels)});")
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
            statements.append(sql + ";")
        else:
            raise UnsupportedCatalog(f"type {name}: unsupported type_kind {obj.get('type_kind')!r}")

    for obj in sorted(by_kind["sequence"], key=lambda x: (x["schema"], x["name"])):
        name = qname(obj["schema"], obj["name"])
        owned_by = obj.get("owned_by")
        if owned_by is not None:
            if not isinstance(owned_by, dict) or owned_by.get("dependency_type") != "a":
                raise UnsupportedCatalog(
                    f"sequence {name}: only ordinary serial-style OWNED BY dependencies are supported; "
                    "identity/internal dependencies require identity-column reconstruction"
                )
            for field in ("schema", "table", "column"):
                if not isinstance(owned_by.get(field), str) or not owned_by[field]:
                    raise UnsupportedCatalog(f"sequence {name}: OWNED BY is missing {field}")
        data_type = obj.get("data_type")
        if not data_type:
            raise UnsupportedCatalog(f"sequence {name}: missing data type")
        statements.append(
            f"CREATE SEQUENCE {name} AS {data_type} INCREMENT BY {obj['increment']} "
            f"MINVALUE {obj['min']} MAXVALUE {obj['max']} START WITH {obj['start']} "
            f"CACHE {obj['cache']}" + (" CYCLE;" if obj.get("cycle") else " NO CYCLE;")
        )

    relations = {(x["schema"], x["name"]): x for x in by_kind["relation"]}
    columns: dict[tuple[str, str], list[dict]] = defaultdict(list)
    for col in by_kind["column"]:
        columns[(col["schema"], col["relation"])].append(col)

    # Tables first, with column defaults/identity and nullability. Constraints
    # are emitted later so foreign keys can refer to any table in the snapshot.
    for key, rel in sorted(relations.items()):
        schema, name = key
        kind = rel.get("relkind")
        if kind in ("v",):
            continue
        if kind != "r":
            raise UnsupportedCatalog(f"relation {schema}.{name}: unsupported relkind {kind!r}; partitioned tables require explicit partition-bound reconstruction")
        if rel.get("access_method") != "heap":
            raise UnsupportedCatalog(
                f"relation {schema}.{name}: access method {rel.get('access_method')!r} "
                "is unsupported; only explicitly captured heap tables can be rendered"
            )
        cols = sorted(columns.get(key, []), key=lambda x: x["ordinal"])
        if not cols:
            raise UnsupportedCatalog(f"table {schema}.{name}: no column records")
        defs = []
        for col in cols:
            part = f"{ident(col['name'])} {col['type']}"
            if col.get("generated"):
                raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: generated columns unsupported")
            if col.get("identity"):
                raise UnsupportedCatalog(f"column {schema}.{name}.{col['name']}: identity sequence ownership is not yet reconstructed")
            elif col.get("default") is not None:
                part += f" DEFAULT {col['default']}"
            if col.get("not_null"):
                part += " NOT NULL"
            defs.append(part)
        prefix = "CREATE TABLE" if kind == "r" else "CREATE TABLE"
        statements.append(f"{prefix} {qname(schema, name)} (\n  " + ",\n  ".join(defs) + "\n) USING heap;")
        if rel.get("rls_enabled"):
            statements.append(f"ALTER TABLE {qname(schema, name)} ENABLE ROW LEVEL SECURITY;")
        if rel.get("rls_forced"):
            statements.append(f"ALTER TABLE {qname(schema, name)} FORCE ROW LEVEL SECURITY;")

    # Attach ordinary sequence ownership only after both the sequence and
    # owning table/column exist. Identity-owned sequences remain fail-closed.
    for obj in sorted(by_kind["sequence"], key=lambda x: (x["schema"], x["name"])):
        owned_by = obj.get("owned_by")
        if owned_by is not None:
            table_key = (owned_by["schema"], owned_by["table"])
            if table_key not in relations or table_key not in columns:
                raise UnsupportedCatalog(
                    f"sequence {obj['schema']}.{obj['name']}: OWNED BY target "
                    f"{owned_by['schema']}.{owned_by['table']} is absent from snapshot"
                )
            if not any(c.get("name") == owned_by["column"] for c in columns[table_key]):
                raise UnsupportedCatalog(
                    f"sequence {obj['schema']}.{obj['name']}: OWNED BY column "
                    f"{owned_by['schema']}.{owned_by['table']}.{owned_by['column']} is absent"
                )
            statements.append(
                f"ALTER SEQUENCE {qname(obj['schema'], obj['name'])} OWNED BY "
                f"{qname(owned_by['schema'], owned_by['table'])}.{ident(owned_by['column'])};"
            )

    for obj in sorted(by_kind["constraint"], key=lambda x: (x["schema"], x["relation"], x["name"])):
        # Only table constraints are emitted; exclusion constraints and NOT VALID
        # are retained through pg_get_constraintdef plus explicit validation.
        if obj.get("type") not in ("p", "u", "f", "c"):
            raise UnsupportedCatalog(f"constraint {obj['schema']}.{obj['relation']}.{obj['name']}: unsupported type {obj.get('type')!r}")
        sql = f"ALTER TABLE {qname(obj['schema'], obj['relation'])} ADD CONSTRAINT {ident(obj['name'])} {obj['definition']}"
        if not obj.get("validated", True):
            sql += " NOT VALID"
        statements.append(sql + ";")

    # Index records backed by constraints are already recreated by ADD CONSTRAINT.
    constraint_names = {(x["schema"], x["name"]) for x in by_kind["constraint"]}
    for obj in sorted(by_kind["index"], key=lambda x: (x["schema"], x["name"])):
        if (obj["schema"], obj["name"]) in constraint_names:
            continue
        if not obj.get("valid") or not obj.get("ready"):
            raise UnsupportedCatalog(f"index {obj['schema']}.{obj['name']}: invalid or not ready")
        definition = obj.get("definition")
        if not definition or not definition.upper().startswith("CREATE "):
            raise UnsupportedCatalog(f"index {obj['schema']}.{obj['name']}: missing CREATE definition")
        statements.append(definition + ";")

    for obj in ordered_views(by_kind["relation"]):
        definition = obj.get("view_definition")
        if not definition:
            raise UnsupportedCatalog(f"view {obj['schema']}.{obj['name']}: missing definition")
        statements.append(f"CREATE VIEW {qname(obj['schema'], obj['name'])} AS\n{definition};")

    for obj in sorted(by_kind["routine"], key=lambda x: (x["schema"], x["name"], x["identity_args"])):
        definition = obj.get("definition")
        if not definition or not definition.lstrip().upper().startswith(("CREATE FUNCTION", "CREATE OR REPLACE FUNCTION", "CREATE PROCEDURE", "CREATE OR REPLACE PROCEDURE")):
            raise UnsupportedCatalog(f"routine {obj['schema']}.{obj['name']}: unsupported or missing definition")
        statements.append(definition.rstrip(";") + ";")

    for obj in sorted(by_kind["policy"], key=lambda x: (x["schema"], x["table"], x["name"])):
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
        statements.append(sql + ";")

    for obj in sorted(by_kind["trigger"], key=lambda x: (x["schema"], x["table"], x["name"])):
        if obj.get("internal"):
            raise UnsupportedCatalog(f"trigger {obj['schema']}.{obj['table']}.{obj['name']}: internal trigger unexpectedly present")
        definition = obj.get("definition")
        if not definition:
            raise UnsupportedCatalog(f"trigger {obj['schema']}.{obj['table']}.{obj['name']}: missing definition")
        statements.append(definition + ";")
        if obj.get("enabled") in ("D", "R", "A"):
            mode = {"D": "DISABLE", "R": "ENABLE REPLICA", "A": "ENABLE ALWAYS"}[obj["enabled"]]
            statements.append(f"ALTER TABLE {qname(obj['schema'], obj['table'])} {mode} TRIGGER {ident(obj['name'])};")

    statements.extend(render_owners(by_kind))
    statements.extend(render_privileges(by_kind.get("privilege", []), by_kind))
    statements.extend(render_default_privileges(by_kind))
    statements.extend(render_database_privileges(by_kind))
    return "-- Generated fail-closed DDL; review before execution.\n" + "\n\n".join(statements) + "\n"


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
