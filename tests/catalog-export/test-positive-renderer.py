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
                "ENABLE ROW LEVEL SECURITY", "FORCE ROW LEVEL SECURITY", "CREATE POLICY", "CREATE ROLE", "GRANT \"kp_fixture_reader\" TO \"kp_fixture_member\"", "ALTER SCHEMA \"kp_positive\" OWNER TO \"kp_fixture_owner\"", "ALTER TABLE \"kp_positive\".\"items\" OWNER TO \"kp_fixture_owner\"", "GRANT SELECT ON TABLE \"kp_positive\".\"items\" TO \"kp_fixture_reader\" WITH GRANT OPTION", "GRANT SELECT ON TABLE \"kp_positive\".\"items\" TO \"kp_fixture_reader\" WITH GRANT OPTION GRANTED BY \"kp_fixture_owner\"", "GRANT SELECT ON TABLE \"kp_positive\".\"items\" TO \"kp_fixture_member\" GRANTED BY \"kp_fixture_reader\"", "GRANT USAGE ON SCHEMA \"kp_positive\" TO \"kp_fixture_reader\"", "GRANT USAGE ON TYPE \"kp_positive\".\"item_state\" TO \"kp_fixture_reader\"", "GRANT USAGE ON SEQUENCE \"kp_positive\".\"item_id_seq\" TO \"kp_fixture_reader\"", "GRANT UPDATE (\"label\") ON TABLE \"kp_positive\".\"items\" TO \"kp_fixture_reader\"", "GRANT EXECUTE ON FUNCTION \"kp_positive\".\"item_count\"() TO \"kp_fixture_reader\"", "ALTER DEFAULT PRIVILEGES FOR ROLE \"kp_fixture_owner\" IN SCHEMA \"kp_positive\" GRANT SELECT ON TABLES TO \"kp_fixture_reader\""]
    missing = [token for token in required if token not in sql]
    if missing:
        raise SystemExit(f"generated DDL missing expected statements: {missing}")
    live_pos = sql.index('CREATE VIEW "kp_positive"."live_items" AS')
    summary_pos = sql.index('CREATE VIEW "kp_positive"."a_live_items_summary" AS')
    if live_pos >= summary_pos:
        raise SystemExit("view dependency order was not topologically reconstructed")
    owner_grant = sql.index('GRANT SELECT ON TABLE "kp_positive"."items" TO "kp_fixture_reader" WITH GRANT OPTION GRANTED BY "kp_fixture_owner"')
    delegated_grant = sql.index('GRANT SELECT ON TABLE "kp_positive"."items" TO "kp_fixture_member" GRANTED BY "kp_fixture_reader"')
    if owner_grant >= delegated_grant:
        raise SystemExit("delegated ACL grant was emitted before its grant-option predecessor")

    # Exercise a non-superuser membership grantor with a captured ADMIN OPTION parent.
    chain_records = list(records)
    chain_records.extend([
        {"kind":"role","name":"kp_fixture_admin","superuser":False,"inherit":True,
         "create_role":False,"create_database":False,"can_login":False,"replication":False,
         "bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"role_membership","granted_role":"kp_fixture_reader","member":"kp_fixture_admin",
         "grantor":"supabase_admin","admin_option":True,"inherit_option":True,"set_option":True},
        {"kind":"role_membership","granted_role":"kp_fixture_reader","member":"kp_fixture_member",
         "grantor":"kp_fixture_admin","admin_option":False,"inherit_option":True,"set_option":True},
    ])
    chain_input = tmp / "membership-chain.jsonl"
    chain_output = tmp / "membership-chain.sql"
    chain_input.write_text("".join(json.dumps(x) + "\n" for x in chain_records))
    chain_run = subprocess.run([sys.executable, str(renderer), "--input", str(chain_input),
                                "--output", str(chain_output)], text=True, capture_output=True)
    if chain_run.returncode != 0:
        raise SystemExit(f"non-superuser membership grantor chain failed: {chain_run.stderr}")
    chain_sql = chain_output.read_text()
    parent_pos = chain_sql.index('GRANT "kp_fixture_reader" TO "kp_fixture_admin" WITH ADMIN OPTION')
    child_pos = chain_sql.index('GRANT "kp_fixture_reader" TO "kp_fixture_member" WITH INHERIT TRUE, SET TRUE GRANTED BY "kp_fixture_admin"')
    if parent_pos >= child_pos:
        raise SystemExit("delegated membership grant was emitted before ADMIN OPTION predecessor")
    for label, extra in [
        ("ownership", {"kind":"schema", "name":"kp_bad_owner", "owner":"some_role", "acl":"{}"}),
        ("ACL", {"kind":"schema", "name":"kp_acl", "acl":"{kp_acl=UC/kp_acl}"}),
        ("dependency", {"kind":"dependency", "object_type":"publication", "object_schema":"kp_positive",
                        "object_identity":"kp_positive.publication", "referenced_type":"schema",
                        "referenced_schema":"kp_positive", "referenced_identity":"kp_positive",
                        "dependency_type":"n"}),
        ("role_unsupported_settings", {"kind":"role", "name":"kp_reader", "superuser":False, "can_login":False, "settings":["malformed-setting"]}),
        ("role_membership", {"kind":"role_membership", "granted_role":"kp_reader",
                             "member":"kp_member", "grantor":"postgres", "admin_option":False}),
        ("membership_missing_admin_option", {"kind":"role_membership", "granted_role":"kp_fixture_owner",
                             "member":"kp_fixture_member", "grantor":"kp_fixture_reader", "admin_option":False}),
        ("privilege", {"kind":"privilege", "object_type":"relation", "schema":"kp_positive",
                       "object_name":"items", "grantee":"kp_reader", "grantor":"postgres",
                       "privilege":"SELECT", "grantable":False}),
        ("public_grant_option", {"kind":"privilege", "object_type":"relation", "schema":"kp_positive",
                       "object_name":"items", "grantee":"PUBLIC", "grantor":"kp_fixture_owner",
                       "privilege":"SELECT", "grantable":True}),
        ("identity_sequence_owned_by", {"kind":"sequence", "schema":"kp_positive", "name":"identity_seq",
                               "data_type":"bigint", "increment":1, "min":1,
                               "max":9223372036854775807, "start":1, "cache":1,
                               "cycle":False, "acl":"{}",
                               "owned_by":{"schema":"kp_positive", "table":"items",
                                           "column":"id", "dependency_type":"i"}}),
        ("missing_view_dependency", {"kind":"relation", "schema":"kp_positive", "name":"orphan_view",
                               "relkind":"v", "view_definition":"SELECT 1",
                               "view_dependencies":[{"schema":"kp_missing","name":"not_present"}]}),
    ]:
        candidate = tmp / f"{label}.jsonl"
        output = tmp / f"{label}.sql"
        candidate.write_text(source.read_text() + json.dumps(extra) + "\n")
        refused = subprocess.run([sys.executable, str(renderer), "--input", str(candidate),
                                  "--output", str(output)], text=True, capture_output=True)
        if refused.returncode != 2 or output.exists() or "DDL generation refused:" not in refused.stderr:
            raise SystemExit(f"{label} case did not fail closed cleanly: rc={refused.returncode}, stderr={refused.stderr!r}")
    if "ALTER SEQUENCE \"kp_positive\".\"item_id_seq\" OWNED BY \"kp_positive\".\"items\".\"id\";" not in sql:
        raise SystemExit("generated DDL missing ordinary sequence OWNED BY")
    print("positive_ddl_generation=passed")
    print("ordinary_sequence_ownership_reconstruction=passed")
    print("role_membership_and_object_owner_reconstruction=passed")
    print("explicit_acl_fail_closed=passed")
    print("owner_granted_acl_reconstruction=passed")
    print("delegated_grantor_chain_reconstruction=passed")
    print("role_membership_admin_option_chain_reconstruction=passed")
    if 'GRANT CONNECT ON DATABASE %I TO PUBLIC GRANTED BY "supabase_admin"' not in sql:
        raise SystemExit("database CONNECT ACL was not reconstructed")
    if 'GRANT TEMPORARY ON DATABASE %I TO PUBLIC GRANTED BY "supabase_admin"' not in sql:
        raise SystemExit("database TEMPORARY ACL was not reconstructed")
    print("database_acl_reconstruction=passed")
    print("default_acl_reconstruction=passed")
    print("view_dependency_topological_order=passed")
    print("catalog_dependency_edge_validation=passed")
    print("unsupported_ownership_acl_role_membership_dependency_identity_sequence_refusal=passed")
    print("partial_output_absence=passed")
