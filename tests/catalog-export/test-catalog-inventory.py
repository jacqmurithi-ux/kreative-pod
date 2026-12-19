#!/usr/bin/env python3
"""Assert full catalog inventory capture and source/restore metadata reconciliation."""
import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

left = Path(sys.argv[1])
right = Path(sys.argv[2])
a = [json.loads(x) for x in left.read_text().splitlines() if x.strip()]
b = [json.loads(x) for x in right.read_text().splitlines() if x.strip()]
if not a or not b:
    raise SystemExit("empty source or restored catalog inventory")

def normalize_guc_array_value(setting):
    # pg_db_role_setting.setconfig is a text[]; PostgreSQL quotes array
    # elements containing commas and doubles embedded quotes. Normalize that
    # array serialization so equivalent GUC values compare semantically.
    key, separator, value = setting.partition("=")
    if separator and len(value) >= 2 and value.startswith('"') and value.endswith('"'):
        value = value[1:-1].replace('""', '"')
    return key + separator + value

def canonical(records):
    normalized = []
    for item in records:
        item = dict(item)
        # The source and target fixture databases intentionally have different
        # names. Normalize only the database identifier, not ownership, ACL
        # entries, grantors, privilege bits, or any other catalog attribute.
        if item.get("kind") == "database_acl":
            item["name"] = "<fixture_database>"
        elif item.get("kind") == "privilege" and item.get("object_type") == "database":
            item["object_name"] = "<fixture_database>"
        elif item.get("kind") == "comment" and item.get("object_type") == "database":
            item["name"] = "<fixture_database>"
        elif item.get("kind") == "role":
            item["settings"] = sorted(normalize_guc_array_value(x) for x in item.get("settings", []))
        normalized.append(item)
    return sorted(json.dumps(x, sort_keys=True, separators=(",", ":")) for x in normalized)

assert normalize_guc_array_value('search_path="public, extensions"') == "search_path=public, extensions"
assert normalize_guc_array_value('search_path="""$user"", public, auth, extensions"') == 'search_path="$user", public, auth, extensions'
ca, cb = canonical(a), canonical(b)
if ca != cb:
    left_set, right_set = set(ca), set(cb)
    raise SystemExit(
        "full catalog inventory differs: "
        f"source_only={sorted(left_set-right_set)[:5]} "
        f"restored_only={sorted(right_set-left_set)[:5]}"
    )

counts = Counter(x["kind"] for x in a)
required = {
    "schema", "relation", "column", "constraint", "index", "routine",
    "trigger", "policy", "extension", "type", "sequence", "role",
    "role_membership", "privilege", "default_acl", "database_acl",
    "event_trigger", "dependency", "access_method",
}
missing = sorted(required - set(counts))
if missing:
    raise SystemExit(f"inventory fixture missed required catalog families: {missing}")

def one(kind, **matches):
    for item in a:
        if item.get("kind") == kind and all(item.get(k) == v for k, v in matches.items()):
            return item
    raise SystemExit(f"missing {kind} record matching {matches}")

one("schema", name="kp_inventory", owner="kp_inventory_owner")
one("relation", schema="kp_inventory", name="jobs", owner="kp_inventory_owner",
    rls_enabled=True, rls_forced=True)
one("extension", name="pgcrypto", schema="extensions", owner="supabase_admin")
one("access_method", name="heap", type="t")
one("type", schema="kp_inventory", name="job_label", type_kind="c")
one("role_membership", granted_role="kp_inventory_reader", member="kp_inventory_member",
    grantor="kp_inventory_owner", admin_option=False, inherit_option=True, set_option=True)
one("privilege", object_type="relation", schema="kp_inventory", object_name="active_jobs",
    grantee="kp_inventory_reader", grantor="kp_inventory_owner", privilege="SELECT")
one("default_acl", schema="kp_inventory", owner="kp_inventory_owner", object_type="r",
    grantee="kp_inventory_reader", grantor="kp_inventory_owner", privilege="SELECT", grantable=False)
one("database_acl", owner="supabase_admin")
one("privilege", object_type="database", object_name="kp_inventory_source",
    grantee="PUBLIC", grantor="supabase_admin",
    privilege="CONNECT", grantable=False)
one("event_trigger", name="kp_inventory_ddl_start")
one("parameter_acl", parameter="plan_filter.filter_select_only")
one("parameter_acl", parameter="plan_filter.statement_cost_limit")
one("comment", object_type="schema", name="public")
one("comment", object_type="language", name="plpgsql")
one("comment", object_type="access method", name="brin")
one("comment", object_type="extension", name="pgcrypto")
database_record = one("database_acl", owner="supabase_admin")
one("comment", object_type="database", name=database_record["name"])
one("dependency", object_schema="extensions", referenced_type="extension",
    referenced_name="pgcrypto", dependency_type="e")
one("dependency", object_schema="kp_inventory", object_name="jobs")
if counts["relation"] < 6 or counts["dependency"] < 10:
    raise SystemExit(f"fixture inventory unexpectedly shallow: {dict(counts)}")

digest = hashlib.sha256("\n".join(ca).encode()).hexdigest()
print("full_catalog_inventory_source_target_equal=passed")
print("canonical_inventory_sha256=" + digest)
if len(sys.argv) > 3:
    Path(sys.argv[3]).write_text(digest + "  canonical_inventory\n")
print("ownership_acl_grantor_membership_default_acl=passed")
print("extension_event_trigger_partition_dependency=passed")
print("catalog_record_counts=" + json.dumps(dict(sorted(counts.items())), sort_keys=True))
