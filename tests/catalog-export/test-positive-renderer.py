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
    # Database ACL rendering must target the destination database, not the
    # source database name recorded in the snapshot, and preserve exact grantor.
    database_records = [
        {"kind":"database_acl","name":"source_database_name","owner":"kp_db_owner","acl":"{}"},
        {"kind":"privilege","object_type":"database","object_name":"source_database_name",
         "grantee":"kp_db_reader","grantor":"kp_db_owner","privilege":"CONNECT","grantable":False},
        {"kind":"privilege","object_type":"database","object_name":"source_database_name",
         "grantee":"PUBLIC","grantor":"kp_db_owner","privilege":"TEMPORARY","grantable":True},
    ]
    database_input = tmp / "database-acl.jsonl"
    database_output = tmp / "database-acl.sql"
    database_input.write_text("\n".join(json.dumps(x) for x in database_records) + "\n")
    database_run = subprocess.run([sys.executable, str(renderer), "--input", str(database_input),
                                   "--output", str(database_output)], text=True, capture_output=True)
    if database_run.returncode != 0:
        raise SystemExit(f"database ACL rendering failed: {database_run.stderr}")
    database_sql = database_output.read_text()
    for token in ("current_database()", "GRANTED BY %I", "kp_db_owner", "CONNECT", "TEMPORARY", "PUBLIC"):
        if token not in database_sql:
            raise SystemExit(f"database ACL DDL missing expected token: {token}")
    bad_database = tmp / "database-missing-grantor.jsonl"
    bad_database.write_text(json.dumps({"kind":"privilege","object_type":"database",
        "object_name":"source_database_name","grantee":"kp_db_reader",
        "privilege":"CONNECT","grantable":False}) + "\n")
    bad_database_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_database),
        "--output", str(tmp / "database-missing-grantor.sql")], text=True, capture_output=True)
    if bad_database_run.returncode != 2:
        raise SystemExit("database ACL without exact grantor did not fail closed")

    # Structured default ACLs: positive rendering and exact-grantor refusal.
    default_acl_records = [
        {"kind":"default_acl","schema":"kp_acl_test","owner":"kp_acl_owner",
         "object_type":"r","grantee":"kp_acl_reader","grantor":"kp_acl_owner",
         "privilege":"SELECT","grantable":True},
        {"kind":"default_acl","schema":None,"owner":"kp_acl_owner",
         "object_type":"f","grantee":"PUBLIC","grantor":"kp_acl_owner",
         "privilege":"EXECUTE","grantable":False},
    ]
    default_input = tmp / "default-acl.jsonl"
    default_output = tmp / "default-acl.sql"
    default_input.write_text("\\n".join(json.dumps(x) for x in default_acl_records) + "\\n")
    default_run = subprocess.run([sys.executable, str(renderer), "--input", str(default_input),
        "--output", str(default_output)], text=True, capture_output=True)
    if default_run.returncode != 0:
        raise SystemExit(f"default ACL rendering failed: {default_run.stderr}")
    default_sql = default_output.read_text()
    for token in ('SET ROLE "kp_acl_owner"', 'FOR ROLE "kp_acl_owner" IN SCHEMA "kp_acl_test"',
                  'GRANT SELECT ON TABLES TO "kp_acl_reader" WITH GRANT OPTION',
                  'GRANT EXECUTE ON FUNCTIONS TO PUBLIC'):
        if token not in default_sql:
            raise SystemExit(f"default ACL DDL missing expected token: {token}")
    bad_default = tmp / "default-acl-wrong-grantor.jsonl"
    bad_default.write_text(json.dumps({**default_acl_records[0], "grantor":"postgres"}) + "\\n")
    bad_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_default),
        "--output", str(tmp / "default-acl-wrong-grantor.sql")], text=True, capture_output=True)
    if bad_run.returncode != 2 or "has no GRANTED BY clause" not in bad_run.stderr:
        raise SystemExit("default ACL with non-owner grantor did not fail closed")
    bad_type = tmp / "default-acl-unsupported-type.jsonl"
    bad_type.write_text(json.dumps({**default_acl_records[0], "object_type":"n"}) + "\\n")
    bad_type_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_type),
        "--output", str(tmp / "default-acl-unsupported-type.sql")], text=True, capture_output=True)
    if bad_type_run.returncode != 2:
        raise SystemExit("unsupported default ACL object type did not fail closed")

    role_records = [
        {"kind":"role","name":"kp2_test_owner","managed":True,"superuser":False,"inherit":True,"create_role":False,"create_database":False,"can_login":False,"replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"role","name":"kp2_test_reader","managed":True,"superuser":False,"inherit":True,"create_role":False,"create_database":False,"can_login":False,"replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"role","name":"kp2_test_member","managed":True,"superuser":False,"inherit":True,"create_role":False,"create_database":False,"can_login":False,"replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"role","name":"kp2_test_grantor","managed":False,"superuser":True,"inherit":False,"create_role":False,"create_database":False,"can_login":False,"replication":False,"bypass_rls":True,"connection_limit":-1,"settings":[]},
        {"kind":"role_membership","granted_role":"kp2_test_reader","member":"kp2_test_owner","grantor":"kp2_test_grantor","admin_option":True,"inherit_option":True,"set_option":True},
        {"kind":"role_membership","granted_role":"kp2_test_reader","member":"kp2_test_member","grantor":"kp2_test_owner","admin_option":False,"inherit_option":True,"set_option":True},
    ]
    role_input = tmp / "roles.jsonl"
    role_output = tmp / "roles.sql"
    role_input.write_text("\n".join(json.dumps(x) for x in role_records) + "\n")
    role_run = subprocess.run([sys.executable, str(renderer), "--input", str(role_input),
                               "--output", str(role_output)], text=True, capture_output=True)
    if role_run.returncode != 0:
        raise SystemExit(f"role DDL generation failed: {role_run.stderr}")
    role_sql = role_output.read_text()
    for token in ('CREATE ROLE "kp2_test_owner"', 'GRANTED BY "kp2_test_grantor"',
                  'GRANTED BY "kp2_test_owner"', 'ADMIN OPTION', 'ADMIN FALSE', 'INHERIT TRUE', 'SET TRUE'):
        if token not in role_sql:
            raise SystemExit(f"role DDL missing expected token: {token}")
    unclassified = tmp / "unclassified.jsonl"
    unclassified.write_text(json.dumps({k:v for k,v in role_records[0].items() if k != "managed"}) + "\n")
    refused = subprocess.run([sys.executable, str(renderer), "--input", str(unclassified),
                              "--output", str(tmp / "unclassified.sql")], text=True, capture_output=True)
    if refused.returncode != 2:
        raise SystemExit("unclassified role did not fail closed")
    # CLI regression: --output must control the exact file written, and a
    # separate pre-existing file must remain untouched.
    requested_output = tmp / "requested-membership-output.sql"
    decoy_output = tmp / "bootstrap-decoy.sql"
    decoy_output.write_text("DO NOT OVERWRITE\\n")
    cli_run = subprocess.run(
        [sys.executable, str(renderer), "--input", str(role_input),
         "--output", str(requested_output)],
        text=True, capture_output=True,
    )
    if cli_run.returncode != 0:
        raise SystemExit(f"CLI output-path invocation failed: {cli_run.stderr}")
    if not requested_output.is_file() or requested_output.stat().st_size == 0:
        raise SystemExit("--output did not create a non-empty requested file")
    if f"output={requested_output}" not in cli_run.stdout.splitlines():
        raise SystemExit(f"renderer did not report requested output path: {cli_run.stdout!r}")
    if "GRANTED BY \"kp2_test_grantor\"" not in requested_output.read_text():
        raise SystemExit("requested output does not contain the expected membership DDL")
    if decoy_output.read_text() != "DO NOT OVERWRITE\\n":
        raise SystemExit("renderer unexpectedly overwrote the decoy output file")
    print("database_acl_target_aware_grantor_rendering=passed")\n    print("default_acl_structured_rendering=passed")
    print("role_membership_ddl_generation=passed")
    print("positive_ddl_generation=passed")
    print("unsupported_catalog_family_refusal=passed")
    print("partial_output_absence=passed")
