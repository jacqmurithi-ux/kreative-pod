#!/usr/bin/env python3
"""Canonical, full-record comparison of two KP2 JSONL catalog snapshots."""
from __future__ import annotations

import hashlib
import json
import sys
from collections import Counter
from pathlib import Path


def normalize_guc_array_value(setting: str) -> str:
    key, separator, value = setting.partition("=")
    if separator and len(value) >= 2 and value.startswith('"') and value.endswith('"'):
        value = value[1:-1].replace('""', '"')
    return key + separator + value


def canonical(records: list[dict]) -> list[str]:
    result = []
    for original in records:
        item = dict(original)
        # Only the current database's name is environment-specific. Preserve
        # owner, grantor, ACL, role settings, and every other captured field.
        if item.get("kind") == "database_acl":
            item["name"] = "<fixture_database>"
        elif item.get("kind") == "privilege" and item.get("object_type") == "database":
            item["object_name"] = "<fixture_database>"
        elif item.get("kind") == "comment" and item.get("object_type") == "database":
            item["name"] = "<fixture_database>"
        elif item.get("kind") == "role":
            item["settings"] = sorted(
                normalize_guc_array_value(value) for value in item.get("settings", [])
            )
        result.append(json.dumps(item, sort_keys=True, separators=(",", ":")))
    return sorted(result)


def load(path: Path) -> list[dict]:
    records = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    if not records:
        raise SystemExit(f"{path}: empty catalog snapshot")
    return records


def main() -> int:
    if len(sys.argv) not in (3, 4):
        raise SystemExit("usage: compare-kp2-snapshots.py SOURCE.jsonl TARGET.jsonl [SUMMARY.txt]")
    source, target = map(lambda value: load(Path(value)), sys.argv[1:3])
    left, right = canonical(source), canonical(target)
    if left != right:
        source_counts, target_counts = Counter(left), Counter(right)
        source_only = list((source_counts - target_counts).elements())
        target_only = list((target_counts - source_counts).elements())
        print("source_only=" + json.dumps(source_only[:10], sort_keys=True), file=sys.stderr)
        print("target_only=" + json.dumps(target_only[:10], sort_keys=True), file=sys.stderr)
        raise SystemExit("full canonical KP2 catalog inventory differs")
    digest = hashlib.sha256("\n".join(left).encode()).hexdigest()
    counts = Counter(item["kind"] for item in source)
    summary = [
        "full_catalog_inventory_source_target_equal=passed",
        "canonical_inventory_sha256=" + digest,
        "source_record_count=" + str(len(source)),
        "target_record_count=" + str(len(target)),
        "catalog_record_counts=" + json.dumps(dict(sorted(counts.items())), sort_keys=True),
    ]
    output = "\n".join(summary) + "\n"
    print(output, end="")
    if len(sys.argv) == 4:
        Path(sys.argv[3]).write_text(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
