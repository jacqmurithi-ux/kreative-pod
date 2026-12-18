#!/usr/bin/env python3
"""Positive DDL test plus fail-closed ownership/ACL/dependency regression tests."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

renderer = Path("scripts/kp2_catalog_ddl.py")
source = Path(sys.argv[1])
records = [json.loads(line) for line in source.read_text().splitlines()]

with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    positive = tmp / "positive.sql"
    run = subprocess.run([sys.executable, str(renderer), "--input", str(source),
                          "--output", str(positive)], text=True, capture_output=True)
    if run.returncode != 0 or not positive.exists():
        raise SystemExit(f"positive DDL generation failed: {run.stderr}")
    sql = positive.read_text()
    required = ["CREATE SCHEMA", "CREATE TYPE", "CREATE SEQUENCE", "CREATE TABLE",
                "ADD CONSTRAINT", "CREATE INDEX", "CREATE VIEW",
                "ENABLE ROW LEVEL SECURITY", "FORCE ROW LEVEL SECURITY", "CREATE POLICY"]
    missing = [token for token in required if token not in sql]
    if missing:
        raise SystemExit(f"generated DDL missing expected statements: {missing}")
    unsupported_records = [
        ("ownership", {"kind":"schema", "name":"kp_bad_owner", "owner":"some_role", "acl":"{}"}),
        ("object_privilege_grantor", {"kind":"privilege", "object_type":"schema", "schema":"kp_positive", "object_name":"kp_positive", "grantee":"PUBLIC", "grantor":"postgres", "privilege":"USAGE", "grantable":False}),
        ("dependency_edge", {"kind":"dependency", "object_type":"type", "object_schema":"kp_positive", "object_name":"item_state", "referenced_type":"schema", "referenced_schema":"kp_positive", "referenced_name":"kp_positive", "dependency_type":"n"}),
        ("extension_installation", {"kind":"extension", "name":"pgcrypto", "version":"1.3"}),
        ("role_attributes", {"kind":"role", "name":"kp_fixture_role", "superuser":False}),
        ("membership_grantor_options", {"kind":"role_membership", "granted_role":"reader", "member":"member", "grantor":"owner", "admin_option":False, "inherit_option":True, "set_option":True}),
        ("default_privileges", {"kind":"default_acl", "schema":"kp_positive", "owner":"owner", "object_type":"r", "acl":"{}"}),
        ("database_privileges", {"kind":"database_acl", "name":"fixture", "owner":"owner", "acl":"{}"}),
        ("event_trigger", {"kind":"event_trigger", "name":"ddl_audit", "event":"ddl_command_start"}),
        ("partitioned_relation", {"kind":"relation", "schema":"kp_positive", "name":"partitioned", "relkind":"p", "owner":None, "acl":"{}"}),
        ("materialized_view", {"kind":"relation", "schema":"kp_positive", "name":"mat", "relkind":"m", "owner":None, "acl":"{}"}),
        ("composite_type", {"kind":"type", "schema":"kp_positive", "name":"composite", "type_kind":"c", "definition":{}, "acl":"{}"}),
    ]
    for label, extra in unsupported_records:
        candidate = tmp / f"{label}.jsonl"
        output = tmp / f"{label}.sql"
        candidate.write_text(source.read_text() + json.dumps(extra) + "\n")
        refused = subprocess.run([sys.executable, str(renderer), "--input", str(candidate),
                                  "--output", str(output)], text=True, capture_output=True)
        if refused.returncode != 2 or output.exists() or "DDL generation refused:" not in refused.stderr:
            raise SystemExit(f"{label} case did not fail closed cleanly: rc={refused.returncode}, stderr={refused.stderr!r}")
    print("positive_ddl_generation=passed")
    print("unsupported_catalog_family_refusal=passed")
    print("partial_output_absence=passed")
