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
        kinds = sorted({record.get("kind") for record in records})
        print("positive_fixture_record_kinds=" + ",".join(kinds), file=sys.stderr)
        print("positive_fixture_record_count=" + str(len(records)), file=sys.stderr)
        print("generated_positive_ddl_begin")
        print(sql)
        print("generated_positive_ddl_end")
        print("positive_fixture_record_kinds=" + ",".join(kinds))
        print("positive_fixture_record_count=" + str(len(records)))
        raise SystemExit(f"generated DDL missing expected statements: {missing}\\n--- generated SQL ---\\n{sql}")
    # A domain default that calls a function is a cross-family dependency.
    # The function must be emitted before CREATE DOMAIN, even though types
    # historically occupied an earlier fixed SQL phase than routines.
    graph_records = [dict(item) for item in records]
    graph_records.extend([
        {"kind":"routine","schema":"kp_positive","name":"domain_default","identity_args":"",
         "return_type":"text","routine_kind":"f",
         "definition":"CREATE OR REPLACE FUNCTION kp_positive.domain_default() RETURNS text LANGUAGE sql AS $f$ SELECT 'ok'::text $f$",
         "owner":"kp_positive_owner"},
        {"kind":"type","schema":"kp_positive","name":"domain_with_function","type_kind":"d",
         "definition":{"base":"text","default":"kp_positive.domain_default()","not_null":False,"domain_constraints":[]},
         "acl":"{}","owner":"kp_positive_owner"},
        {"kind":"dependency","object_type":"type","object_schema":"kp_positive",
         "object_name":"domain_with_function","object_identity":"kp_positive.domain_with_function",
         "object_sub_id":0,"referenced_type":"function","referenced_schema":"kp_positive",
         "referenced_name":"domain_default","referenced_identity":"kp_positive.domain_default()",
         "referenced_sub_id":0,"dependency_type":"n","object_captured":True,"referenced_captured":True},
    ])
    graph_input = tmp / "cross-family-dependency.jsonl"
    graph_output = tmp / "cross-family-dependency.sql"
    graph_input.write_text("\n".join(json.dumps(item) for item in graph_records) + "\n")
    graph_run = subprocess.run([sys.executable, str(renderer), "--input", str(graph_input),
        "--output", str(graph_output)], text=True, capture_output=True)
    if graph_run.returncode != 0:
        raise SystemExit(f"cross-family dependency rendering failed: {graph_run.stderr}")
    graph_sql = graph_output.read_text()
    function_position = graph_sql.index("CREATE OR REPLACE FUNCTION kp_positive.domain_default()")
    domain_position = graph_sql.index('CREATE DOMAIN "kp_positive"."domain_with_function"')
    if function_position >= domain_position:
        raise SystemExit(
            "dependency scheduler emitted a domain before its function prerequisite: "
            f"function={function_position}, domain={domain_position}"
        )
    if "-- KP2-EXECUTION-ORDER" not in graph_sql or "global_graph_order=passed" not in graph_sql:
        raise SystemExit("generated SQL omitted executable dependency-order evidence")

    # Full snapshots must surface known unsupported catalog families with
    # a precise refusal and no partial SQL output.
    unsupported_catalog_input = tmp / "unsupported-catalog.jsonl"
    unsupported_catalog_output = tmp / "unsupported-catalog.sql"
    unsupported_catalog_input.write_text(
        source.read_text()
        + json.dumps({"kind":"unsupported_catalog","family":"foreign_table",
                      "identity":"external.remote_rows",
                      "reason":"foreign table DDL is not supported"}) + "\n"
    )
    unsupported_catalog_run = subprocess.run(
        [sys.executable, str(renderer), "--input", str(unsupported_catalog_input),
         "--output", str(unsupported_catalog_output)], text=True, capture_output=True
    )
    if (unsupported_catalog_run.returncode != 2 or unsupported_catalog_output.exists()
            or "unsupported catalog family 'foreign_table' at 'external.remote_rows'" not in unsupported_catalog_run.stderr):
        raise SystemExit(
            "unsupported catalog family did not fail closed with identity: "
            f"rc={unsupported_catalog_run.returncode}, output_exists={unsupported_catalog_output.exists()}, "
            f"stderr={unsupported_catalog_run.stderr!r}"
        )

    unsupported_records = [
        ("ownership", {"kind":"schema", "name":"kp_bad_owner", "owner":"some_role", "acl":"{}"}),
        ("object_privilege_grantor", {"kind":"privilege", "object_type":"schema", "schema":"kp_positive", "object_name":"kp_positive", "grantee":"PUBLIC", "grantor":"postgres", "privilege":"USAGE", "grantable":False}),
        ("dependency_edge", {"kind":"dependency", "object_type":"type", "object_schema":"kp_positive", "object_name":"item_state", "referenced_type":"schema", "referenced_schema":"kp_positive", "referenced_name":"kp_positive", "dependency_type":"n"}),
        ("extension_installation", {"kind":"extension", "name":"pgcrypto", "version":"1.3"}),
        ("role_attributes", {"kind":"role", "name":"kp_fixture_role", "superuser":False}),
        ("membership_grantor_options", {"kind":"role_membership", "granted_role":"reader", "member":"member", "grantor":"owner", "admin_option":False, "inherit_option":True, "set_option":True}),
        ("partitioned_relation", {"kind":"relation", "schema":"kp_positive", "name":"partitioned", "relkind":"p", "owner":None, "acl":"{}"}),
        ("materialized_view", {"kind":"relation", "schema":"kp_positive", "name":"mat", "relkind":"m", "owner":None, "acl":"{}"}),
        ("composite_type", {"kind":"type", "schema":"kp_positive", "name":"composite", "type_kind":"c", "definition":{}, "acl":"{}"}),
        ("unsupported_catalog_family", {"kind":"unsupported_catalog",
            "family":"aggregate_or_window_routine","identity":"kp_positive.unsupported_agg(integer)",
            "reason":"pg_proc.prokind=a"}),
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
    default_input.write_text("\n".join(json.dumps(x) for x in default_acl_records) + "\n")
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
    bad_default.write_text(json.dumps({**default_acl_records[0], "grantor":"postgres"}) + "\n")
    bad_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_default),
        "--output", str(tmp / "default-acl-wrong-grantor.sql")], text=True, capture_output=True)
    if bad_run.returncode != 2 or "has no GRANTED BY clause" not in bad_run.stderr:
        raise SystemExit("default ACL with non-owner grantor did not fail closed")
    bad_type = tmp / "default-acl-unsupported-type.jsonl"
    bad_type.write_text(json.dumps({**default_acl_records[0], "object_type":"n"}) + "\n")
    bad_type_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_type),
        "--output", str(tmp / "default-acl-unsupported-type.sql")], text=True, capture_output=True)
    if bad_type_run.returncode != 2:
        raise SystemExit("unsupported default ACL object type did not fail closed")

    # Event triggers require a captured superuser owner and an exact
    # zero-argument event_trigger-returning function. They are emitted after
    # their function definition, with tag filters and enabled state preserved.
    event_records = [
        {"kind":"role","name":"kp2_event_owner","managed":False,"superuser":True,
         "inherit":True,"create_role":False,"create_database":False,"can_login":True,
         "replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"routine","schema":"kp2_fixture","name":"event_fn","identity_args":"",
         "return_type":"event_trigger","routine_kind":"f",
         "definition":"CREATE OR REPLACE FUNCTION kp2_fixture.event_fn() RETURNS event_trigger LANGUAGE plpgsql AS $f$ BEGIN RETURN; END $f$",
         "owner":"kp2_event_owner"},
        {"kind":"event_trigger","name":"ddl_audit","event":"ddl_command_start",
         "enabled":"R","tags":["CREATE TABLE","ALTER TABLE"],"owner":"kp2_event_owner",
         "function_schema":"kp2_fixture","function_name":"event_fn","function_identity_args":""},
        {"kind":"dependency","object_type":"event trigger","object_schema":None,
         "object_name":"ddl_audit","object_identity":"event trigger ddl_audit","object_sub_id":0,
         "referenced_type":"function","referenced_schema":"kp2_fixture","referenced_name":"event_fn",
         "referenced_identity":"kp2_fixture.event_fn()","referenced_sub_id":0,
         "dependency_type":"n","object_captured":True,"referenced_captured":True},
        {"kind":"event_trigger_inventory","complete":True,"count":1},
    ]
    event_input = tmp / "event-trigger.jsonl"
    event_output = tmp / "event-trigger.sql"
    event_input.write_text("\n".join(json.dumps(x) for x in event_records) + "\n")
    event_run = subprocess.run([sys.executable, str(renderer), "--input", str(event_input),
        "--output", str(event_output)], text=True, capture_output=True)
    if event_run.returncode != 0:
        raise SystemExit(f"event trigger rendering failed: {event_run.stderr}")
    event_sql = event_output.read_text()
    required_event_tokens = (
        "RETURNS event_trigger",
        'CREATE EVENT TRIGGER \"ddl_audit\" ON ddl_command_start',
        "WHEN TAG IN (''ALTER TABLE'', ''CREATE TABLE'')",
        'EXECUTE FUNCTION \"kp2_fixture\".\"event_fn\"()',
        'ALTER EVENT TRIGGER "ddl_audit" ENABLE REPLICA',
        "target has event triggers absent from source snapshot",
    )
    missing_event_tokens = [token for token in required_event_tokens if token not in event_sql]
    if missing_event_tokens:
        raise SystemExit(
            f"event trigger DDL missing tokens {missing_event_tokens!r}: {event_sql}"
        )
    if event_sql.index("CREATE OR REPLACE FUNCTION") > event_sql.index("CREATE EVENT TRIGGER"):
        raise SystemExit("event trigger was emitted before its referenced function")
    state_clause = 'ALTER EVENT TRIGGER "ddl_audit" ENABLE REPLICA'
    create_clause = 'CREATE EVENT TRIGGER \"ddl_audit\"'
    if event_sql.rindex(create_clause) > event_sql.rindex(state_clause):
        raise SystemExit(
            "event trigger enabled state was not applied after creation; "
            f"create_index={event_sql.rindex(create_clause)} state_index={event_sql.rindex(state_clause)}\\n{event_sql}"
        )
    partial_event_input = tmp / "event-trigger-partial.jsonl"
    partial_event_output = tmp / "event-trigger-partial.sql"
    partial_event_input.write_text("\n".join(json.dumps(x) for x in event_records[:-1]) + "\n")
    partial_event_run = subprocess.run([sys.executable, str(renderer), "--input", str(partial_event_input),
        "--output", str(partial_event_output)], text=True, capture_output=True)
    if partial_event_run.returncode != 0:
        raise SystemExit(
            "partial event-trigger fixture failed to render: "
            f"rc={partial_event_run.returncode}, stderr={partial_event_run.stderr!r}"
        )
    partial_event_sql = partial_event_output.read_text()
    if "target has event triggers absent from source snapshot" in partial_event_sql:
        raise SystemExit(
            "partial event-trigger fixture unexpectedly emitted target-inventory guard:\\n"
            + partial_event_sql
        )
    incomplete_manifest_records = event_records[:-1] + [
        {"kind":"snapshot_manifest","format_version":1,"complete_families":["schema","relation","column","constraint","index","routine","trigger","policy","extension","type","sequence","role","role_membership","privilege","default_acl","database_acl","event_trigger","dependency","unsupported_catalog","access_method","parameter_acl","comment"]}
    ]
    incomplete_manifest_input = tmp / "event-trigger-manifest-without-inventory.jsonl"
    incomplete_manifest_output = tmp / "event-trigger-manifest-without-inventory.sql"
    incomplete_manifest_input.write_text(
        "\n".join(json.dumps(x) for x in incomplete_manifest_records) + "\n"
    )
    incomplete_manifest_run = subprocess.run([
        sys.executable, str(renderer), "--input", str(incomplete_manifest_input),
        "--output", str(incomplete_manifest_output)
    ], text=True, capture_output=True)
    if (incomplete_manifest_run.returncode != 2 or incomplete_manifest_output.exists()
            or "requires an event-trigger inventory marker" not in incomplete_manifest_run.stderr):
        raise SystemExit(
            "complete snapshot manifest without event-trigger inventory evidence did not fail closed: "
            f"rc={incomplete_manifest_run.returncode}, output_exists={incomplete_manifest_output.exists()}, "
            f"phrase_present={'requires an event-trigger inventory marker' in incomplete_manifest_run.stderr}, "
            f"stderr={incomplete_manifest_run.stderr!r}"
        )

    def event_refusal(label, mutate, phrase):
        bad = [dict(x) for x in event_records]
        mutate(bad)
        path = tmp / f"event-trigger-{label}.jsonl"
        output = tmp / f"event-trigger-{label}.sql"
        path.write_text("\n".join(json.dumps(x) for x in bad) + "\n")
        result = subprocess.run([sys.executable, str(renderer), "--input", str(path),
            "--output", str(output)], text=True, capture_output=True)
        if result.returncode != 2 or output.exists() or phrase not in result.stderr:
            raise SystemExit(
                f"event trigger {label} did not fail closed: "
                f"rc={result.returncode}, output_exists={output.exists()}, "
                f"phrase_present={phrase in result.stderr}, stderr={result.stderr!r}"
            )

    event_refusal("missing-function",
        lambda rows: rows.pop(1), "referenced function is not captured")
    event_refusal("wrong-return-type",
        lambda rows: rows[1].update(return_type="text"), "not an event_trigger function")
    event_refusal("non-superuser-owner",
        lambda rows: rows[0].update(superuser=False), "not a captured superuser")
    event_refusal("bad-enabled-state",
        lambda rows: rows[2].update(enabled="X"), "invalid enabled state")
    event_refusal("invalid-tag-event",
        lambda rows: rows[2].update(event="sql_drop"), "WHEN TAG is not valid")
    event_refusal("duplicate-tags",
        lambda rows: rows[2].update(tags=["CREATE TABLE","CREATE TABLE"]), "duplicate event tags")
    event_refusal("incomplete-inventory",
        lambda rows: rows[-1].update(complete=False), "event-trigger inventory manifest is incomplete")
    event_refusal("inventory-count-mismatch",
        lambda rows: rows[-1].update(count=2), "captured count does not match event-trigger records")

    # Extension prerequisites must resolve to a captured extension and
    # captured member routine. The member routine is supplied by CREATE
    # EXTENSION, not emitted as a duplicate CREATE FUNCTION statement.
    extension_records = [
        {"kind":"role","name":"kp2_extension_owner","managed":False,"superuser":True,
         "inherit":True,"create_role":False,"create_database":False,"can_login":True,
         "replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"schema","name":"kp2_extensions","owner":"kp2_extension_owner","acl":"{}"},
        {"kind":"extension","name":"kp2_demo_ext","version":"1.0","schema":"kp2_extensions",
         "owner":"kp2_extension_owner","relocatable":True},
        # Deliberately place the prerequisite after its dependent in the input.
        {"kind":"extension","name":"kp2_base_ext","version":"1.0","schema":"kp2_extensions",
         "owner":"kp2_extension_owner","relocatable":True},
        {"kind":"routine","schema":"kp2_extensions","name":"demo_member","identity_args":"",
         "return_type":"void","routine_kind":"f",
         "definition":"CREATE OR REPLACE FUNCTION kp2_extensions.demo_member() RETURNS void LANGUAGE sql AS $f$ SELECT 1 $f$",
         "owner":"kp2_extension_owner"},
        {"kind":"routine","schema":"kp2_extensions","name":"pgp_armor_headers","identity_args":"text",
         "return_type":"record","routine_kind":"f",
         "definition":"CREATE OR REPLACE FUNCTION kp2_extensions.pgp_armor_headers(text, OUT key text, OUT value text) RETURNS SETOF record LANGUAGE c AS 'pgcrypto','pgp_armor_headers'",
         "owner":"kp2_extension_owner"},
        {"kind":"dependency","object_type":"function","object_schema":"kp2_extensions",
         "object_name":None,"object_identity":"kp2_extensions.demo_member()","object_sub_id":0,
         "referenced_type":"extension","referenced_schema":None,"referenced_name":"kp2_demo_ext",
         "referenced_identity":"kp2_demo_ext","referenced_sub_id":0,"dependency_type":"e",
         "object_captured":True,"referenced_captured":True},
        {"kind":"dependency","object_type":"function","object_schema":"kp2_extensions",
         "object_name":None,"object_identity":"kp2_extensions.pgp_armor_headers(pg_catalog.text)","object_sub_id":0,
         "referenced_type":"extension","referenced_schema":None,"referenced_name":"kp2_demo_ext",
         "referenced_identity":"kp2_demo_ext","referenced_sub_id":0,"dependency_type":"e",
         "object_captured":True,"referenced_captured":True},
        {"kind":"dependency","object_type":"extension","object_schema":None,
         "object_name":"kp2_demo_ext","object_identity":"kp2_demo_ext","object_sub_id":0,
         "referenced_type":"extension","referenced_schema":None,"referenced_name":"kp2_base_ext",
         "referenced_identity":"kp2_base_ext","referenced_sub_id":0,"dependency_type":"n",
         "object_captured":True,"referenced_captured":True},
        {"kind":"dependency","object_type":"extension","object_schema":None,
         "object_name":"kp2_demo_ext","object_identity":"kp2_demo_ext","object_sub_id":0,
         "referenced_type":"schema","referenced_schema":None,"referenced_name":"kp2_extensions",
         "referenced_identity":"kp2_extensions","referenced_sub_id":0,"dependency_type":"n",
         "object_captured":True,"referenced_captured":True},
        {"kind":"extension","name":"zheap_ext","version":"1.0","schema":"kp2_extensions",
         "owner":"kp2_extension_owner","relocatable":True},
        {"kind":"access_method","name":"zheap","type":"t","handler":"zheap_tableam_handler(internal)"},
        {"kind":"dependency","object_type":"access method","object_schema":None,
         "object_name":"zheap","object_identity":"zheap","object_sub_id":0,
         "referenced_type":"extension","referenced_schema":None,"referenced_name":"zheap_ext",
         "referenced_identity":"zheap_ext","referenced_sub_id":0,"dependency_type":"e",
         "object_captured":True,"referenced_captured":True},
    ]
    extension_input = tmp / "extension-prerequisite.jsonl"
    extension_output = tmp / "extension-prerequisite.sql"
    extension_input.write_text("\n".join(json.dumps(x) for x in extension_records) + "\n")
    extension_run = subprocess.run([sys.executable, str(renderer), "--input", str(extension_input),
        "--output", str(extension_output)], text=True, capture_output=True)
    if extension_run.returncode != 0:
        raise SystemExit(
            "extension prerequisite rendering failed: "
            f"stderr={extension_run.stderr!r}, input={extension_input.read_text()!r}"
        )
    extension_sql = extension_output.read_text()
    if "CREATE EXTENSION IF NOT EXISTS \"kp2_demo_ext\"" not in extension_sql:
        raise SystemExit("extension prerequisite was not installed")
    if extension_sql.index('CREATE EXTENSION IF NOT EXISTS "kp2_base_ext"') > extension_sql.index('CREATE EXTENSION IF NOT EXISTS "kp2_demo_ext"'):
        raise SystemExit("extension-to-extension prerequisite was not installed before its dependent extension")
    if "CREATE OR REPLACE FUNCTION kp2_extensions.demo_member" in extension_sql:
        raise SystemExit("extension-owned routine was incorrectly emitted as standalone DDL")
    if "CREATE OR REPLACE FUNCTION kp2_extensions.pgp_armor_headers" in extension_sql:
        raise SystemExit("OUT-parameter extension-owned routine was incorrectly emitted as standalone DDL")
    if extension_sql.index("CREATE SCHEMA") > extension_sql.index("CREATE EXTENSION"):
        raise SystemExit("extension prerequisite was emitted before its required schema")
    if extension_sql.index('CREATE EXTENSION IF NOT EXISTS "zheap_ext"') > extension_sql.index("FROM pg_am am WHERE am.amname='zheap'"):
        raise SystemExit("extension-owned access method was checked before its provider extension")

    parameter_records = [
        {"kind":"role","name":"kp_param_owner","managed":False,"superuser":True,"inherit":True,
         "create_role":False,"create_database":False,"can_login":False,"replication":False,
         "bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"role","name":"kp_param_reader","managed":False,"superuser":False,"inherit":True,
         "create_role":False,"create_database":False,"can_login":False,"replication":False,
         "bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"schema","name":"extensions","owner":"kp_param_owner","acl":"{}"},
        {"kind":"extension","name":"plan_filter","version":"1.0","schema":"extensions",
         "owner":"kp_param_owner","relocatable":True},
        {"kind":"dependency","object_type":"extension","object_schema":None,
         "object_name":"plan_filter","object_identity":"plan_filter","object_sub_id":0,
         "referenced_type":"schema","referenced_schema":None,"referenced_name":"extensions",
         "referenced_identity":"extensions","referenced_sub_id":0,"dependency_type":"n",
         "object_captured":True,"referenced_captured":True},
        {"kind":"parameter_acl","parameter":"plan_filter.filter_select_only",
         "grantee":"kp_param_reader","grantor":"kp_param_owner","privilege":"SET","grantable":True},
        {"kind":"parameter_acl","parameter":"plan_filter.statement_cost_limit",
         "grantee":"PUBLIC","grantor":"kp_param_owner","privilege":"ALTER SYSTEM","grantable":False},
    ]
    parameter_input = tmp / "parameter-acl.jsonl"
    parameter_output = tmp / "parameter-acl.sql"
    parameter_input.write_text("\n".join(json.dumps(x) for x in parameter_records) + "\n")
    parameter_jsonl = parameter_input.read_text()
    for line_number, line in enumerate(parameter_jsonl.splitlines(), 1):
        try:
            json.loads(line)
        except json.JSONDecodeError as exc:
            raise SystemExit(
                f"parameter ACL fixture JSONL invalid at line {line_number}: {exc}; "
                f"content={parameter_jsonl!r}"
            )
    parameter_run = subprocess.run([sys.executable, str(renderer), "--input", str(parameter_input),
        "--output", str(parameter_output)], text=True, capture_output=True)
    if parameter_run.returncode != 0:
        print("parameter_acl_input_records=" + str(len(parameter_records)), file=sys.stderr)
        print("parameter_acl_input_begin", file=sys.stderr)
        print(parameter_input.read_text(), file=sys.stderr)
        print("parameter_acl_input_end", file=sys.stderr)
        raise SystemExit(f"parameter ACL rendering failed: {parameter_run.stderr!r}")
    parameter_sql = parameter_output.read_text()
    if parameter_sql.index('CREATE EXTENSION IF NOT EXISTS "plan_filter"') > parameter_sql.index('GRANT SET ON PARAMETER "plan_filter"."filter_select_only"'):
        raise SystemExit("parameter ACL was emitted before its extension prerequisite")
    for token in (
        'GRANT SET ON PARAMETER "plan_filter"."filter_select_only" TO "kp_param_reader" WITH GRANT OPTION GRANTED BY "kp_param_owner";',
        'GRANT ALTER SYSTEM ON PARAMETER "plan_filter"."statement_cost_limit" TO PUBLIC GRANTED BY "kp_param_owner";',
    ):
        if token not in parameter_sql:
            raise SystemExit(f"parameter ACL DDL missing {token!r}")
    bad_parameter_records = [dict(x) for x in parameter_records]
    bad_parameter_records[-1]["privilege"] = "SELECT"
    bad_parameter_input = tmp / "parameter-acl-unsupported.jsonl"
    bad_parameter_output = tmp / "parameter-acl-unsupported.sql"
    bad_parameter_input.write_text("\n".join(json.dumps(x) for x in bad_parameter_records) + "\n")
    bad_parameter_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_parameter_input),
        "--output", str(bad_parameter_output)], text=True, capture_output=True)
    if bad_parameter_run.returncode != 2 or bad_parameter_output.exists() or "unsupported privilege" not in bad_parameter_run.stderr:
        raise SystemExit(f"unsupported parameter ACL did not fail closed: {bad_parameter_run.stderr!r}")

    bad_extension_records = [dict(x) for x in extension_records]
    bad_extension_edge = next(
        record for record in bad_extension_records
        if record.get("object_type") == "extension" and record.get("referenced_type") == "extension"
    )
    bad_extension_edge["referenced_name"] = "missing_extension"
    bad_extension_edge["referenced_identity"] = "missing_extension"
    bad_extension_input = tmp / "extension-missing-prerequisite.jsonl"
    bad_extension_input.write_text("\n".join(json.dumps(x) for x in bad_extension_records) + "\n")
    bad_extension_output = tmp / "extension-missing-prerequisite.sql"
    bad_extension_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_extension_input),
        "--output", str(bad_extension_output)], text=True, capture_output=True)
    if bad_extension_run.returncode != 2 or bad_extension_output.exists() or "uncaptured extension" not in bad_extension_run.stderr:
        raise SystemExit(
            "unresolved extension prerequisite did not fail closed: "
            f"rc={bad_extension_run.returncode}, output_exists={bad_extension_output.exists()}, "
            f"stderr={bad_extension_run.stderr!r}"
        )

    complete_event_inventory = [
        {"kind":"snapshot_manifest","format_version":1,"scope":"full_catalog",
         "complete_families":["schema","relation","column","constraint","index","routine",
             "trigger","policy","extension","type","sequence","role","role_membership",
             "privilege","default_acl","database_acl","event_trigger","dependency","unsupported_catalog","access_method","parameter_acl","comment"]},
        {"kind":"event_trigger_inventory","complete":True,"count":0},
    ]
    complete_input = tmp / "complete-empty-event-inventory.jsonl"
    complete_output = tmp / "complete-empty-event-inventory.sql"
    complete_input.write_text("\n".join(json.dumps(x) for x in complete_event_inventory) + "\n")
    complete_run = subprocess.run([sys.executable, str(renderer), "--input", str(complete_input),
        "--output", str(complete_output)], text=True, capture_output=True)
    if complete_run.returncode != 0:
        raise SystemExit(f"complete empty event inventory failed: {complete_run.stderr}")
    if "target has event triggers absent from source snapshot" not in complete_output.read_text():
        raise SystemExit("complete empty event inventory did not guard against target-only event triggers")
    bad_inventory = [dict(x) for x in complete_event_inventory]
    bad_inventory[1] = {"kind":"event_trigger_inventory","complete":True,"count":1}
    bad_input = tmp / "mismatched-event-inventory.jsonl"
    bad_input.write_text("\n".join(json.dumps(x) for x in bad_inventory) + "\n")
    bad_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_input),
        "--output", str(tmp / "mismatched-event-inventory.sql")], text=True, capture_output=True)
    if bad_run.returncode != 2 or "captured count does not match event-trigger records" not in bad_run.stderr:
        raise SystemExit(
            "mismatched event-trigger inventory count did not fail closed: "
            f"rc={bad_run.returncode}, output_exists={Path(tmp / 'mismatched-event-inventory.sql').exists()}, "
            f"stderr={bad_run.stderr!r}"
        )

    comment_records = [
        {"kind":"role","name":"kp_comment_owner","managed":True,"superuser":True,
         "inherit":True,"create_role":False,"create_database":False,"can_login":False,
         "replication":False,"bypass_rls":False,"connection_limit":-1,"settings":[]},
        {"kind":"schema","name":"kp_comment_schema","owner":"kp_comment_owner","acl":"{}"},
        {"kind":"extension","name":"kp_comment_ext","version":"1.0","schema":"kp_comment_schema",
         "owner":"kp_comment_owner","relocatable":True},
        {"kind":"access_method","name":"heap","type":"t","handler":"heap_tableam_handler(internal)"},
        {"kind":"comment","object_type":"schema","name":"kp_comment_schema","description":"schema note"},
        {"kind":"comment","object_type":"extension","name":"kp_comment_ext","description":"extension note"},
        {"kind":"comment","object_type":"language","name":"plpgsql","description":"language note"},
        {"kind":"comment","object_type":"access method","name":"heap","description":"access method note"},
        {"kind":"comment","object_type":"database","name":"kp_comment_db","description":"database note"},
        {"kind":"comment","object_type":"role","name":"kp_comment_owner","description":"role note"},
    ]
    comment_input = tmp / "comments.jsonl"
    comment_output = tmp / "comments.sql"
    comment_input.write_text("\n".join(json.dumps(x) for x in comment_records) + "\n")
    comment_run = subprocess.run([sys.executable, str(renderer), "--input", str(comment_input),
        "--output", str(comment_output)], text=True, capture_output=True)
    if comment_run.returncode != 0:
        raise SystemExit(f"comment DDL generation failed: {comment_run.stderr}")
    comment_sql = comment_output.read_text()
    for token in (
        'COMMENT ON SCHEMA "kp_comment_schema" IS \'schema note\';',
        'COMMENT ON EXTENSION "kp_comment_ext" IS \'extension note\';',
        'COMMENT ON LANGUAGE "plpgsql" IS \'language note\';',
        'COMMENT ON ACCESS METHOD "heap" IS \'access method note\';',
        "COMMENT ON DATABASE %I IS %L",
        "current_database()",
        'COMMENT ON ROLE "kp_comment_owner" IS \'role note\';',
    ):
        if token not in comment_sql:
            raise SystemExit(f"comment DDL missing expected statement: {token}")
    if 'COMMENT ON DATABASE "kp_comment_db"' in comment_sql:
        raise SystemExit("database comment incorrectly hard-codes the source database name")
    bad_comment_input = tmp / "unsupported-comment.jsonl"
    bad_comment_input.write_text(json.dumps({"kind":"comment","object_type":"operator",
        "name":"kp_comment_op","description":"unsupported"}) + "\n")
    bad_comment_run = subprocess.run([sys.executable, str(renderer), "--input", str(bad_comment_input),
        "--output", str(tmp / "unsupported-comment.sql")], text=True, capture_output=True)
    if bad_comment_run.returncode != 2 or "unsupported object family" not in bad_comment_run.stderr:
        raise SystemExit("unsupported comment object family did not fail closed")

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
    # Partial role fixtures must not assert that their event-trigger
    # inventory is complete; only full snapshots carry that completeness marker.
    if "target has event triggers absent from source snapshot" in role_sql:
        raise SystemExit(
            "partial role-only fixture unexpectedly contains event-trigger guard; "
            f"input={role_input.read_text()!r}\\noutput={role_sql!r}"
        )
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
    print("database_acl_target_aware_grantor_rendering=passed")
    print("default_acl_structured_rendering=passed")
    print("role_membership_ddl_generation=passed")
    print("positive_ddl_generation=passed")
    print("unsupported_catalog_family_refusal=passed")
    print("partial_output_absence=passed")
