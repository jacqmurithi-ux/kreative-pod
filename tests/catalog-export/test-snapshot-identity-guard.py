#!/usr/bin/env python3
"""Negative and positive tests for the KP2 source extraction identity gate."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

import psycopg
from psycopg import sql

ROOT = Path(__file__).resolve().parents[2]
SNAPSHOTTER = ROOT / "scripts" / "kp2_catalog_snapshot.py"
SOURCE_DSN = os.environ["DATABASE_URL"]
ADMIN_DSN = os.environ["ADMIN_DATABASE_URL"]
EXPORTER = "kp_fixture_exporter"
SCHEMA = "kp_fixture"
DATABASE = "kp2_catalog_fixture"


def run_snapshot(label: str, should_succeed: bool) -> None:
    with tempfile.TemporaryDirectory(prefix="kp2-identity-") as directory:
        output = Path(directory) / "snapshot.jsonl"
        output.write_text("stale-output-must-not-survive\n")
        result = subprocess.run(
            [sys.executable, str(SNAPSHOTTER), "--output", str(output)],
            env=os.environ.copy(), capture_output=True, text=True,
        )
        if should_succeed:
            if result.returncode != 0 or not output.is_file() or output.stat().st_size == 0:
                raise SystemExit(f"{label}: expected successful snapshot\n{result.stdout}\n{result.stderr}")
            if "server_version_num=170011" not in result.stdout:
                raise SystemExit(f"{label}: exact PostgreSQL 17.11 evidence missing")
            print(f"{label}=passed")
        else:
            if result.returncode == 0:
                raise SystemExit(f"{label}: unsafe identity was accepted")
            if output.exists() or output.with_name(output.name + ".tmp").exists():
                raise SystemExit(f"{label}: failed invocation left stale/partial snapshot output")
            print(f"{label}=rejected")


def admin(statement: str) -> None:
    with psycopg.connect(ADMIN_DSN, autocommit=True) as connection:
        connection.execute(statement)


# An indirect, non-privileged role membership must still be rejected.
admin("CREATE ROLE kp_fixture_privileged NOLOGIN")
admin("CREATE ROLE kp_fixture_indirect NOLOGIN")
try:
    admin("GRANT kp_fixture_privileged TO kp_fixture_indirect")
    admin(f"GRANT kp_fixture_indirect TO {EXPORTER}")
    run_snapshot("inherited_role_membership", False)
finally:
    admin(f"REVOKE kp_fixture_indirect FROM {EXPORTER}")
    admin("REVOKE kp_fixture_privileged FROM kp_fixture_indirect")
    admin("DROP ROLE kp_fixture_indirect")
    admin("DROP ROLE kp_fixture_privileged")

# ADMIN OPTION is explicitly outside the source identity contract, even
# when INHERIT is disabled. The MEMBER guard must reject this membership.
admin("CREATE ROLE kp_fixture_admin_option NOLOGIN")
try:
    admin(f"GRANT kp_fixture_admin_option TO {EXPORTER} WITH ADMIN OPTION")
    run_snapshot("admin_option_membership", False)
finally:
    admin(f"REVOKE ADMIN OPTION FOR kp_fixture_admin_option FROM {EXPORTER}")
    admin(f"REVOKE kp_fixture_admin_option FROM {EXPORTER}")
    admin("DROP ROLE kp_fixture_admin_option")

# Effective CREATE on any application schema is outside the extraction contract.
admin(f"GRANT CREATE ON SCHEMA {SCHEMA} TO {EXPORTER}")
try:
    run_snapshot("schema_create_privilege", False)
finally:
    admin(f"REVOKE CREATE ON SCHEMA {SCHEMA} FROM {EXPORTER}")

# DDL-capable table privileges are rejected as well as data-write privileges.
admin("GRANT TRIGGER ON TABLE kp_fixture.orders TO kp_fixture_exporter")
try:
    run_snapshot("table_trigger_privilege", False)
finally:
    admin("REVOKE TRIGGER ON TABLE kp_fixture.orders FROM kp_fixture_exporter")

admin("GRANT MAINTAIN ON TABLE kp_fixture.orders TO kp_fixture_exporter")
try:
    run_snapshot("table_maintain_privilege", False)
finally:
    admin("REVOKE MAINTAIN ON TABLE kp_fixture.orders FROM kp_fixture_exporter")

# Database CREATE is also rejected, even when the role has no elevated attributes.
admin(f"GRANT CREATE ON DATABASE {DATABASE} TO {EXPORTER}")
try:
    run_snapshot("database_create_privilege", False)
finally:
    admin(f"REVOKE CREATE ON DATABASE {DATABASE} FROM {EXPORTER}")

run_snapshot("least_privilege_positive_snapshot", True)
