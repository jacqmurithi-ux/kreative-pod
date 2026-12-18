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
)

def row(signature, suffix="x"):
    obj, ref, code = signature
    return {
        "kind": "dependency",
        "object_type": obj,
        "object_schema": "fixture",
        "object_name": "object_" + suffix,
        "object_identity": "fixture.object_" + suffix,
        "object_catalog": "pg_class",
        "object_oid": 10001,
        "object_sub_id": 0,
        "referenced_type": ref,
        "referenced_schema": "fixture" if ref != "schema" else None,
        "referenced_name": "referenced_" + suffix,
        "referenced_identity": "fixture.referenced_" + suffix,
        "referenced_catalog": "pg_class",
        "referenced_oid": 10002,
        "referenced_sub_id": 0,
        "dependency_type": code,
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

def rejects(records, phrase):
    try:
        validate_dependencies(records)
    except DependencyContractError as exc:
        assert phrase in str(exc), str(exc)
    else:
        raise AssertionError(f"expected rejection containing {phrase!r}")

rejects([row(("operator", "type", "n"))], "unsupported object family")
bad = row(("function", "schema", "n"))
bad["dependency_type"] = "z"
rejects([bad], "unsupported dependency type")
bad = row(("function", "schema", "n"))
del bad["referenced_identity"]
rejects([bad], "referenced_identity")
duplicate = row(("function", "schema", "n"))
rejects([duplicate, dict(duplicate)], "duplicate dependency edge")
# Same human-readable endpoint may correspond to distinct pg_depend rows;
# catalog OIDs distinguish rows while both are retained in the plan.
parallel = row(("index", "table column", "a"))
parallel2 = dict(parallel, object_oid=10003)
parallel_plan = validate_dependencies([parallel, parallel2])
assert len(parallel_plan.automatic_edges) == 2
bad = row(("function", "schema", "n"))
bad["referenced_schema"] = ""
rejects([bad], "referenced_schema")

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
