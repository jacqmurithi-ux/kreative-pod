"""Strict validation and restore-phase planning for pg_depend evidence.

Dependency rows are metadata, never standalone SQL statements. The contract
classifies edges into prerequisite, ordinary ordering, and deferred ownership
phases. Unknown edge families fail closed.
"""
from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import dataclass
import heapq

class DependencyContractError(ValueError):
    pass

# Endpoint labels emitted by PostgreSQL 17 pg_identify_object. This is an
# allowlist, not a promise that every corresponding object DDL is implemented.
KNOWN_ENDPOINT_TYPES = {
    "schema", "extension", "language", "access method", "type", "composite type",
    "domain constraint", "function", "procedure", "aggregate", "table", "table column",
    "table constraint", "index", "sequence", "view", "view column", "event trigger",
    "materialized view", "materialized view column", "operator", "operator class",
    "operator family", "collation", "conversion", "text search configuration",
    "text search dictionary", "text search parser", "text search template",
    "transform", "cast", "foreign data wrapper", "foreign server", "publication",
    "subscription", "parameter", "large object",
}

# Observed and intentionally supported edge signatures for the PostgreSQL
# 17.11 fixture. Expanding this matrix requires a fixture and reconciliation.
SUPPORTED_EDGE_SIGNATURES = {
    ("composite type", "type", "i"),
    ("domain constraint", "type", "a"),
    ("function", "extension", "e"),
    ("table", "extension", "e"),
    ("type", "extension", "e"),
    ("type", "function", "n"),
    ("view", "extension", "e"),
    ("view", "table", "n"),
    ("view", "table column", "n"),
    ("view", "function", "n"),
    ("view", "type", "n"),
    ("view", "operator", "n"),
    ("view", "sequence", "n"),
    ("materialized view", "table", "n"),
    ("materialized view", "table column", "n"),
    ("materialized view", "function", "n"),
    ("materialized view", "type", "n"),
    ("materialized view", "operator", "n"),
    ("materialized view", "sequence", "n"),
    ("table", "access method", "n"),
    # An access method depends on its handler routine; emit the handler first.
    ("access method", "function", "n"),
    ("index", "access method", "n"),
    ("access method", "extension", "e"),
    # Aggregate endpoints are inventoried so the renderer can refuse them
    # explicitly via unsupported_catalog rather than failing snapshot capture.
    ("aggregate", "schema", "n"),
    ("aggregate", "type", "n"),
    ("aggregate", "function", "n"),
    ("extension", "extension", "n"),
    ("extension", "schema", "n"),
    ("operator", "type", "n"),
    ("event trigger", "function", "n"),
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
    ("table column", "function", "n"),
    ("table column", "sequence", "n"),
    ("table column", "type", "n"),
    ("table constraint", "index", "n"),
    ("table constraint", "table column", "a"),
    ("table constraint", "table column", "n"),
    ("type", "materialized view", "i"),
    ("type", "schema", "n"),
    ("type", "function", "n"),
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
    topological_order: tuple[str, ...]

def _required_text(row: dict, field: str, index: int) -> str:
    value = row.get(field)
    if not isinstance(value, str) or not value.strip():
        raise DependencyContractError(
            f"dependency record {index}: {field} must be a non-empty string"
        )
    return value

def topological_order(edges: list[dict]) -> tuple[str, ...]:
    """Return a deterministic prerequisite-first order for n/e edges."""
    adjacency = defaultdict(set)
    indegree = {}
    # CREATE EXTENSION installs all of its member objects atomically.
    # Scheduling those members individually creates artificial cycles for
    # extension-owned handlers/access methods (extension -> handler -> access
    # method -> extension). Keep every edge in the evidence plan, but do not
    # turn an extension-member object's dependencies into standalone DDL order.
    extension_member_providers = {
        edge["object_identity"]: edge["referenced_identity"] for edge in edges
        if edge.get("dependency_type") == "e"
        and edge.get("referenced_type") == "extension"
    }
    extension_members = set(extension_member_providers)
    for edge in edges:
        prerequisite = edge["referenced_identity"]
        dependent = edge["object_identity"]
        # A normal dependent object that references an extension-owned member
        # depends on CREATE EXTENSION, not on a standalone member DDL statement.
        prerequisite = extension_member_providers.get(prerequisite, prerequisite)
        indegree.setdefault(prerequisite, 0)
        indegree.setdefault(dependent, 0)
        if dependent in extension_members:
            continue
        # An extension-owned procedural language and its extension can share
        # one identity; extension installation creates the language atomically.
        if (prerequisite == dependent
                and edge.get("object_type") == "language"
                and edge.get("referenced_type") == "extension"
                and edge.get("dependency_type") == "e"):
            continue
        if dependent not in adjacency[prerequisite]:
            adjacency[prerequisite].add(dependent)
            indegree[dependent] += 1
    ready = [node for node, degree in indegree.items() if degree == 0]
    heapq.heapify(ready)
    ordered = []
    while ready:
        node = heapq.heappop(ready)
        ordered.append(node)
        for dependent in sorted(adjacency[node]):
            indegree[dependent] -= 1
            if indegree[dependent] == 0:
                heapq.heappush(ready, dependent)
    if len(ordered) != len(indegree):
        raise DependencyContractError("normal dependency graph contains a cycle")
    return tuple(ordered)

def validate_dependencies(records: list[dict]) -> DependencyPlan:
    """Validate every dependency row and classify it without dropping edges."""
    dependencies = [r for r in records if r.get("kind") == "dependency"]
    # Dependencies form a multiset: PostgreSQL can emit multiple catalog
    # rows with the same stable endpoint identity. Preserve multiplicity.
    prerequisites, ordering, automatic, internal = [], [], [], []
    counts = Counter()

    for index, row in enumerate(dependencies, 1):
        ot = _required_text(row, "object_type", index)
        oi = _required_text(row, "object_identity", index)
        on = row.get("object_name")
        if on is not None and (not isinstance(on, str) or not on.strip()):
            raise DependencyContractError(
                f"dependency record {index}: object_name must be null or non-empty"
            )
        if ot in {"extension", "access method", "language"} and (not isinstance(on, str) or not on.strip()):
            raise DependencyContractError(
                f"dependency record {index}: extension object_name is required"
            )
        oschema = row.get("object_schema")
        if ot in {"event trigger", "extension", "access method", "language", "schema"}:
            if oschema is not None:
                raise DependencyContractError(
                    f"dependency record {index}: {ot} object_schema must be null"
                )
        elif not isinstance(oschema, str) or not oschema:
            raise DependencyContractError(
                f"dependency record {index}: object_schema must be non-empty"
            )
        rt = _required_text(row, "referenced_type", index)
        ri = _required_text(row, "referenced_identity", index)
        rn = row.get("referenced_name")
        if rn is not None and (not isinstance(rn, str) or not rn.strip()):
            raise DependencyContractError(
                f"dependency record {index}: referenced_name must be null or non-empty"
            )
        if rt == "extension" and (not isinstance(rn, str) or not rn.strip()):
            raise DependencyContractError(
                f"dependency record {index}: referenced extension name is required"
            )
        code = _required_text(row, "dependency_type", index)
        rschema = row.get("referenced_schema")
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
        if row.get("object_captured") is not True:
            raise DependencyContractError(
                f"dependency record {index}: object endpoint is not captured"
            )
        if row.get("referenced_captured") is not True:
            raise DependencyContractError(
                f"dependency record {index}: referenced endpoint is not captured"
            )

        signature = (ot, rt, code)
        extension_member_edge = code == "e" and rt == "extension" and ot not in {"schema", "extension"}
        if signature not in SUPPORTED_EDGE_SIGNATURES and not extension_member_edge:
            raise DependencyContractError(
                f"dependency record {index}: unsupported edge signature {signature!r}"
            )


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

    ordered = topological_order(prerequisites + ordering)
    return DependencyPlan(
        prerequisite_edges=tuple(prerequisites),
        ordering_edges=tuple(ordering),
        automatic_edges=tuple(automatic),
        internal_edges=tuple(internal),
        edge_counts=dict(sorted(counts.items())),
        topological_order=ordered,
    )
