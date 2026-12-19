#!/usr/bin/env python3
"""Positive and negative tests for the PostgreSQL dependency contract."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from kp2_dependency_contract import (
    DependencyContractError,
    SUPPORTED_EDGE_SIGNATURES,
    validate_dependencies,
    topological_order,
)

def row(signature, suffix="x"):
    obj, ref, code = signature
    return {
        "kind": "dependency",
        "object_type": obj,
        "object_schema": None if obj in {"event trigger", "extension", "access method", "language"} else "fixture",
        "object_name": "object_" + suffix,
        "object_identity": "fixture.object_" + suffix,
        "object_sub_id": 0,
        "referenced_type": ref,
        "referenced_schema": None if ref in {"schema", "extension", "access method", "language"} else "fixture",
        "referenced_name": "referenced_" + suffix,
        "referenced_identity": "fixture.referenced_" + suffix,
        "referenced_sub_id": 0,
        "dependency_type": code,
        "object_captured": True,
        "referenced_captured": True,
    }

# Every explicitly supported signature is accepted and assigned to exactly one
# phase. The original records remain unchanged.
fixture = [row(sig, str(i)) for i, sig in enumerate(sorted(SUPPORTED_EDGE_SIGNATURES))]
plan = validate_dependencies(fixture)
assert len(plan.prerequisite_edges) + len(plan.ordering_edges) + len(plan.automatic_edges) + len(plan.internal_edges) == len(fixture)
assert plan.edge_counts == {
    code: sum(1 for r in fixture if r["dependency_type"] == code)
    for code in sorted({r["dependency_type"] for r in fixture})
}
assert sum(plan.edge_counts.values()) == len(fixture)
assert all(r in fixture for r in plan.prerequisite_edges + plan.ordering_edges + plan.automatic_edges + plan.internal_edges)

# Extension-to-extension normal dependencies are explicit prerequisites.
extension_chain = row(("extension", "extension", "n"), "chain")
extension_chain.update(
    object_name="dependent_ext", object_identity="dependent_ext",
    referenced_name="base_ext", referenced_identity="base_ext",
)
extension_plan = validate_dependencies([extension_chain])
assert extension_plan.ordering_edges == (extension_chain,)
assert extension_plan.topological_order.index("base_ext") < extension_plan.topological_order.index("dependent_ext")
extension_schema_edge = row(("extension", "schema", "n"), "extension-schema")
extension_schema_edge.update(
    object_name="pgcrypto", object_identity="pgcrypto",
    referenced_name="extensions", referenced_identity="extensions",
)
extension_schema_plan = validate_dependencies([extension_schema_edge])
assert extension_schema_plan.topological_order.index("extensions") < extension_schema_plan.topological_order.index("pgcrypto")
language_member = row(("language", "extension", "e"), "language-extension")
language_member.update(
    object_name="plpgsql", object_identity="plpgsql",
    referenced_name="plpgsql", referenced_identity="plpgsql",
)
function_language = row(("function", "language", "n"), "function-language")
function_language.update(
    object_identity="kp_fixture.uses_plpgsql()",
    referenced_name="plpgsql", referenced_identity="plpgsql",
)
language_plan = validate_dependencies([language_member, function_language])
assert language_plan.topological_order.index("plpgsql") < language_plan.topological_order.index("kp_fixture.uses_plpgsql()")
extension_schema_edge = row(("extension", "schema", "n"), "schema-prerequisite")
extension_schema_edge.update(
    object_name="demo_ext", object_identity="demo_ext",
    referenced_name="extensions", referenced_identity="extensions",
)
extension_schema_plan = validate_dependencies([extension_schema_edge])
assert extension_schema_plan.topological_order.index("extensions") < extension_schema_plan.topological_order.index("demo_ext")
# Domain defaults can depend on a function. The function must precede the
# domain even though the renderer's traditional family phase placed types first.
domain_default_edge = row(("type", "function", "n"), "domain-default")
domain_default_edge.update(
    object_name="defaulted_text",
    object_identity="fixture.defaulted_text",
    referenced_name="domain_default",
    referenced_identity="fixture.domain_default()",
)
domain_default_plan = validate_dependencies([domain_default_edge])
assert domain_default_plan.topological_order.index("fixture.domain_default()") < domain_default_plan.topological_order.index("fixture.defaulted_text")

# A table-column DEFAULT that calls an extension member depends on installing
# the provider extension, not on a standalone member function statement.
extension_default_member = row(("function", "extension", "e"), "extension-default-member")
extension_default_member.update(
    object_name="digest", object_identity="extensions.digest(text,text)",
    referenced_name="pgcrypto", referenced_identity="pgcrypto",
)
column_default_function = row(("table column", "function", "n"), "column-default-function")
column_default_function.update(
    object_name="items", object_identity="fixture.items.fingerprint",
    referenced_name="digest", referenced_identity="extensions.digest(text,text)",
)
column_default_plan = validate_dependencies([extension_default_member, column_default_function])
assert column_default_plan.topological_order.index("pgcrypto") < column_default_plan.topological_order.index("fixture.items.fingerprint")

# A table-column DEFAULT that calls an extension member depends on installing
# the provider extension, not on a standalone member function statement.
extension_default_member = row(("function", "extension", "e"), "extension-default-member")
extension_default_member.update(
    object_name="digest", object_identity="extensions.digest(text,text)",
    referenced_name="pgcrypto", referenced_identity="pgcrypto",
)
column_default_function = row(("table column", "function", "n"), "column-default-function")
column_default_function.update(
    object_name="items", object_identity="fixture.items.fingerprint",
    referenced_name="digest", referenced_identity="extensions.digest(text,text)",
)
column_default_plan = validate_dependencies([extension_default_member, column_default_function])
assert column_default_plan.topological_order.index("pgcrypto") < column_default_plan.topological_order.index("fixture.items.fingerprint")

# The production fixture's observed distribution is represented exactly.
observed = (
    [row(("function", "extension", "e"), f"ext{i}") for i in range(36)]
    + [row(("function", "schema", "n"), f"schema{i}") for i in range(38)]
    + [row(("type", "type", "i"), f"internal{i}") for i in range(21)]
    + [row(("table constraint", "table column", "n"), f"normal{i}") for i in range(21)]
    + [row(("table", "table", "a"), f"auto{i}") for i in range(10)]
)
observed_plan = validate_dependencies(observed)
assert sum(observed_plan.edge_counts.values()) == 126
assert observed_plan.edge_counts == {"a": 10, "e": 36, "i": 21, "n": 59}
# Supabase PostgreSQL 17.11 extension membership includes functions, tables,
# views and types; custom table access methods are explicit prerequisites.
extension_families = [
    row(("function", "extension", "e"), "function"),
    row(("table", "extension", "e"), "table"),
    row(("view", "extension", "e"), "view"),
    row(("type", "extension", "e"), "type"),
    row(("table", "access method", "n"), "am"),
]
for item, expected in zip(extension_families, ("function", "table", "view", "type", "access method")):
    assert item["object_type"] == "table" if expected == "access method" else item["object_type"] == expected
extension_family_plan = validate_dependencies(extension_families)
assert extension_family_plan.edge_counts == {"e": 4, "n": 1}

# PostgreSQL 17.11 exposes custom access methods whose handler routine
# must be created before the access method itself. Preserve this real edge.
access_method_handler = row(("access method", "function", "n"), "access-method-handler")
access_method_handler.update(
    object_name="custom_am", object_identity="custom_am",
    referenced_name="am_handler", referenced_identity="fixture.am_handler(internal)",
)
access_method_plan = validate_dependencies([access_method_handler])
assert access_method_plan.topological_order.index("fixture.am_handler(internal)") < access_method_plan.topological_order.index("custom_am")
# A real extension-owned handler/access-method cycle is not an ordering
# cycle: CREATE EXTENSION installs both members atomically. Preserve the
# evidence while excluding extension members from standalone DDL ordering.
extension_handler = row(("function", "extension", "e"), "orioledb-handler")
extension_handler.update(
    object_name="orioledb_tableam_handler",
    object_identity="extensions.orioledb_tableam_handler(internal)",
    referenced_name="orioledb", referenced_identity="orioledb",
)
extension_access_method = row(("access method", "extension", "e"), "orioledb-am")
extension_access_method.update(
    object_name="orioledb", object_identity="orioledb",
    referenced_name="orioledb", referenced_identity="orioledb",
)
extension_handler_prerequisite = row(("access method", "function", "n"), "orioledb-handler-prereq")
extension_handler_prerequisite.update(
    object_name="orioledb", object_identity="orioledb",
    referenced_name="orioledb_tableam_handler",
    referenced_identity="extensions.orioledb_tableam_handler(internal)",
)
extension_owned_plan = validate_dependencies([
    extension_handler, extension_access_method, extension_handler_prerequisite,
])
assert len(extension_owned_plan.prerequisite_edges) == 2
assert len(extension_owned_plan.ordering_edges) == 1
assert set(extension_owned_plan.topological_order) == {
    "orioledb", "extensions.orioledb_tableam_handler(internal)",
}

def rejects(records, phrase):
    try:
        validate_dependencies(records)
    except DependencyContractError as exc:
        assert phrase in str(exc), str(exc)
    else:
        raise AssertionError(f"expected rejection containing {phrase!r}")

operator_type_edge = row(("operator", "type", "n"), "operator-type")
operator_type_plan = validate_dependencies([operator_type_edge])
assert operator_type_plan.topological_order.index("fixture.referenced_operator-type") < operator_type_plan.topological_order.index("fixture.object_operator-type")
aggregate_type_edge = row(("aggregate", "type", "n"), "aggregate-type")
aggregate_type_plan = validate_dependencies([aggregate_type_edge])
assert aggregate_type_plan.topological_order.index("fixture.referenced_aggregate-type") < aggregate_type_plan.topological_order.index("fixture.object_aggregate-type")
unknown_family = row(("function", "schema", "n"), "unknown-family")
unknown_family["object_type"] = "unrecognized_catalog_family"
rejects([unknown_family], "unsupported object family")
bad_extension_edge = dict(extension_chain, referenced_name=None)
rejects([bad_extension_edge], "referenced extension name is required")
bad = row(("function", "schema", "n"))
bad["dependency_type"] = "z"
rejects([bad], "unsupported dependency type")
bad = row(("function", "schema", "n"))
del bad["referenced_identity"]
rejects([bad], "referenced_identity")
# Dependency evidence is a multiset: repeated stable endpoints can
# represent distinct pg_depend rows and must never be dropped.
duplicate = row(("function", "schema", "n"))
duplicate_plan = validate_dependencies([duplicate, dict(duplicate)])
assert len(duplicate_plan.ordering_edges) == 2
bad = row(("function", "schema", "n"))
bad["referenced_schema"] = ""
rejects([bad], "referenced_schema")
bad = row(("function", "schema", "n"))
bad["object_captured"] = False
rejects([bad], "object endpoint is not captured")
bad = row(("function", "schema", "n"))
bad["referenced_captured"] = False
rejects([bad], "referenced endpoint is not captured")

# Prerequisites are ordered before dependent objects, deterministically.
ordered = topological_order([
    {"referenced_identity": "fixture.schema", "object_identity": "fixture.table"},
    {"referenced_identity": "fixture.table", "object_identity": "fixture.index"},
])
assert ordered.index("fixture.schema") < ordered.index("fixture.table") < ordered.index("fixture.index")
try:
    topological_order([
        {"referenced_identity": "fixture.a", "object_identity": "fixture.b"},
        {"referenced_identity": "fixture.b", "object_identity": "fixture.a"},
    ])
except DependencyContractError as exc:
    assert "contains a cycle" in str(exc)
else:
    raise AssertionError("cyclic dependency graph was not rejected")

# Non-dependency records are not silently reclassified as dependency evidence.
assert validate_dependencies([{"kind": "schema", "name": "fixture"}]).edge_counts == {}

print("dependency_contract_supported_signatures=passed")
print("dependency_contract_phase_accounting=passed")
print("dependency_contract_positive_negative_tests=passed")

# When supplied, validate the exact JSONL emitted by the live PostgreSQL
# 17.11 snapshot query as well as the synthetic positive/negative cases.
if len(sys.argv) > 1:
    source_path = Path(sys.argv[1])
    source_records = [json.loads(line) for line in source_path.read_text().splitlines()]
    source_plan = validate_dependencies(source_records)
    source_count = sum(source_plan.edge_counts.values())
    assert source_count > 0, "real snapshot contains no dependency evidence"
    print(f"dependency_contract_real_snapshot_edges={source_count}")
