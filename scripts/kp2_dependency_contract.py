"""Strict validation and restore-phase planning for pg_depend evidence.

Dependency rows are metadata, never standalone SQL statements. The contract
classifies edges into prerequisite, ordinary ordering, and deferred ownership
phases. Unknown edge families fail closed.
"""
from __future__ import annotations

from collections import Counter
from dataclasses import dataclass

class DependencyContractError(ValueError):
    pass

# Endpoint labels emitted by PostgreSQL 17 pg_identify_object. This is an
# allowlist, not a promise that every corresponding object DDL is implemented.
KNOWN_ENDPOINT_TYPES = {
    "schema", "extension", "language", "type", "composite type",
    "domain constraint", "function", "procedure", "table", "table column",
    "table constraint", "index", "sequence", "view", "view column",
    "materialized view", "materialized view column",
}

# Observed and intentionally supported edge signatures for the PostgreSQL
# 17.11 fixture. Expanding this matrix requires a fixture and reconciliation.
SUPPORTED_EDGE_SIGNATURES = {
    ("composite type", "type", "i"),
    ("domain constraint", "type", "a"),
    ("function", "extension", "e"),
    ("function", "language", "n"),
    ("function", "schema", "n"),
    ("index", "table column", "a"),
    ("index", "table constraint", "i"),
    ("index", "type", "n"),
    ("materialized view", "schema", "n"),
    ("materialized view column", "type", "n"),
    ("sequence", "schema", "n"),
    ("sequence", "table column", "i"),
    ("table", "schema", "n"),
    ("table", "table", "a"),
    ("table column", "table", "i"),
    ("table column", "type", "n"),
    ("table constraint", "index", "n"),
    ("table constraint", "table column", "a"),
    ("table constraint", "table column", "n"),
    ("type", "materialized view", "i"),
    ("type", "schema", "n"),
    ("type", "table", "i"),
    ("type", "type", "i"),
    ("type", "view", "i"),
    ("view", "schema", "n"),
    ("view column", "type", "n"),
}

@dataclass(frozen=True)
class DependencyPlan:
    prerequisite_edges: tuple[dict, ...]
    ordering_edges: tuple[dict, ...]
    automatic_edges: tuple[dict, ...]
    internal_edges: tuple[dict, ...]
    edge_counts: dict[str, int]

def _required_text(row: dict, field: str, index: int) -> str:
    value = row.get(field)
    if not isinstance(value, str) or not value.strip():
        raise DependencyContractError(
            f"dependency record {index}: {field} must be a non-empty string"
        )
    return value

def validate_dependencies(records: list[dict]) -> DependencyPlan:
    """Validate every dependency row and classify it without dropping edges."""
    dependencies = [r for r in records if r.get("kind") == "dependency"]
    seen = set()
    prerequisites, ordering, automatic, internal = [], [], [], []
    counts = Counter()

    for index, row in enumerate(dependencies, 1):
        ot = _required_text(row, "object_type", index)
        oi = _required_text(row, "object_identity", index)
        on = _required_text(row, "object_name", index)
        oschema = _required_text(row, "object_schema", index)
        rt = _required_text(row, "referenced_type", index)
        ri = _required_text(row, "referenced_identity", index)
        rn = row.get("referenced_name")
        if rn is not None and (not isinstance(rn, str) or not rn.strip()):
            raise DependencyContractError(
                f"dependency record {index}: referenced_name must be null or non-empty"
            )
        code = _required_text(row, "dependency_type", index)
        rschema = row.get("referenced_schema")
        object_catalog = _required_text(row, "object_catalog", index)
        referenced_catalog = _required_text(row, "referenced_catalog", index)
        object_oid = row.get("object_oid")
        referenced_oid = row.get("referenced_oid")
        if type(object_oid) is not int or object_oid <= 0:
            raise DependencyContractError(
                f"dependency record {index}: object_oid must be a positive integer"
            )
        if type(referenced_oid) is not int or referenced_oid <= 0:
            raise DependencyContractError(
                f"dependency record {index}: referenced_oid must be a positive integer"
            )
        object_sub_id = row.get("object_sub_id")
        referenced_sub_id = row.get("referenced_sub_id")
        if type(object_sub_id) is not int or object_sub_id < 0:
            raise DependencyContractError(
                f"dependency record {index}: object_sub_id must be a non-negative integer"
            )
        if type(referenced_sub_id) is not int or referenced_sub_id < 0:
            raise DependencyContractError(
                f"dependency record {index}: referenced_sub_id must be a non-negative integer"
            )

        if ot not in KNOWN_ENDPOINT_TYPES:
            raise DependencyContractError(
                f"dependency record {index}: unsupported object family {ot!r}"
            )
        if rt not in KNOWN_ENDPOINT_TYPES:
            raise DependencyContractError(
                f"dependency record {index}: unsupported referenced family {rt!r}"
            )
        if rschema is not None and (not isinstance(rschema, str) or not rschema):
            raise DependencyContractError(
                f"dependency record {index}: referenced_schema must be null or non-empty"
            )
        if code not in {"n", "a", "i", "e"}:
            raise DependencyContractError(
                f"dependency record {index}: unsupported dependency type {code!r}"
            )

        signature = (ot, rt, code)
        if signature not in SUPPORTED_EDGE_SIGNATURES:
            raise DependencyContractError(
                f"dependency record {index}: unsupported edge signature {signature!r}"
            )

        key = (object_catalog, object_oid, object_sub_id, referenced_catalog, referenced_oid, referenced_sub_id, code)
        if key in seen:
            raise DependencyContractError(
                f"dependency record {index}: duplicate dependency edge {key!r}"
            )
        seen.add(key)

        # Retain the original row byte-for-byte at the JSON value level.
        # e = extension prerequisite; n = normal creation-order edge;
        # a = automatic ownership/attachment to reconcile after creation;
        # i = internal catalog relationship, verified but not emitted as DDL.
        if code == "e":
            prerequisites.append(row)
        elif code == "n":
            ordering.append(row)
        elif code == "a":
            automatic.append(row)
        else:
            # Internal edges are evidence-only relationships; they are
            # retained and reconciled, never emitted as standalone DDL.
            internal.append(row)
        counts[code] += 1

    return DependencyPlan(
        prerequisite_edges=tuple(prerequisites),
        ordering_edges=tuple(ordering),
        automatic_edges=tuple(automatic),
        internal_edges=tuple(internal),
        edge_counts=dict(sorted(counts.items())),
    )
