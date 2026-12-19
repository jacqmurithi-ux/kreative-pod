# Isolated full-catalog inventory rehearsal — 2026-12-19

## Result

**PASS for synthetic catalog capture and same-cluster source/restore inventory reconciliation. NOT a production recovery certification.**

- Repository: `jacqmurithi-ux/kreative-pod`
- PR: #15 (Draft, unmerged)
- Tested commit: `d99f7bc19571bf2281c0dec1da499026137e5f20`
- PostgreSQL: Supabase image pinned to `supabase/postgres@sha256:811d24b35354f7ec9384db1042ff33c33dd51e4ce9af79496c6d6ceef4029a6f`
- Server version: `170011` (PostgreSQL 17.11)
- Workflow: [Run #50392702457](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50392702457)
- Evidence artifact: [kp2-full-catalog-inventory-evidence](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50392702457)
- Artifact SHA-256: `0a992148a0c9dc3d132277233dd1edc97b1850e699cba1fe1a2195fa5ab1024a`

## Synthetic fixture coverage

The fixture contains no customer or production data. It exercises:

- Ownership: dedicated schema and relation owner `kp_inventory_owner`.
- Object ACL grantor: view and table privileges granted by the object owner.
- Role membership grantor chain: `supabase_admin` grants the reader role to the owner with ADMIN OPTION; the non-superuser owner then grants it to a member with explicit INHERIT and SET options.
- Default privileges scoped to the fixture schema.
- Extensions: `pgcrypto` in the `extensions` schema, including extension-member dependency records.
- Dependencies: table/type/function/extension and relation dependency edges.
- Object families: enum, domain, standalone composite type, sequence, identity sequence, heap tables, partitioned table and child partition, partial index, view, materialized view, function, trigger, RLS policy and event trigger.
- Metadata: columns, constraints, comments, schema and database ACLs, role attributes, memberships and object privileges.

The snapshotter captured **290 records** in each database. The per-kind inventory was:

| Catalog kind | Records |
|---|---:|
| dependency | 126 |
| routine | 38 |
| column | 33 |
| role_membership | 23 |
| privilege | 20 |
| relation | 8 |
| constraint | 5 |
| index | 4 |
| schema | 3 |
| type | 3 |
| extension | 2 |
| sequence | 2 |
| database_acl | 1 |
| default_acl | 1 |
| event_trigger | 1 |
| policy | 1 |
| trigger | 1 |
| role | 18 |

## Reconciliation and integrity

The fixture was created in one disposable database, schema-dumped, and restored into a second disposable database on the same PostgreSQL 17.11 instance. The restored materialized view was refreshed before comparison so its populated state matched the source.

The comparison canonicalizes **only** the database name in the database-ACL record (the two test databases necessarily have different names). All other catalog fields and duplicate records are retained and compared. The result was exact equality:

- Source records: 290
- Restored records: 290
- Canonical inventory SHA-256: `4aae034d06e49d643abda81b2f308b7cb6cb49ac283204da1dc0e7a2d76aad4b`
- Source raw snapshot SHA-256: `5dd1f4e44ea47ebf5b829965a3881649a02d81bd435b91f2c6766e99de6fc11e`
- Restored raw snapshot SHA-256: `e7b8a156bb4a98289531004745c0548d3d415147b1241ac405c536dd3a57c4c3`
- Schema dump SHA-256: `470033db155fe86ea96ca7b047bb7ab52663563942131e00a1db678fac358819`

The raw snapshot hashes differ because the database name differs; the canonical inventory hash records the exact normalized comparison. The workflow verified all files against its SHA-256 manifest.

## Fail-closed behavior

The inventory contains object families and metadata that the current DDL renderer does not yet reconstruct. The workflow explicitly ran the renderer against the full snapshot and required exit code 2, a refusal diagnostic, and no output file. It refused on `database_acl` as expected.

The narrow positive DDL fixture also passed its separate source-versus-restored definition comparison. Expanded negative tests cover ownership, ACL/grantor records, dependencies, extensions, roles, memberships, default/database ACLs, event triggers, partitioned and materialized relations, and composite types.

The companion identity fixture workflow also passed its synthetic `BYPASSRLS` and write-privilege rejection checks in [Run #50392702524](https://github.com/jacqmurithi-ux/kreative-pod/actions/runs/50392702524). The production export job was skipped.

## Explicit limits

This is an **inventory capture and reconciliation rehearsal**, not proof that the custom DDL renderer can restore these object families. The full inventory is intentionally refused by the renderer.

The two databases share one disposable PostgreSQL cluster. Therefore cluster-wide roles and role memberships are visible identically in both databases; this test verifies their capture, including the non-superuser grantor/options, but does not prove cross-cluster role and membership reconstruction. That needs a separate-cluster rehearsal.

Other remaining work includes full renderer support or explicit fail-closed classification for foreign tables/FDW servers and mappings, range and multirange types, base types, operators, casts, collations, publications/subscriptions, and any additional production catalog families found by a complete baseline. Extension installation and extension-member dependency capture were exercised, but extension recreation/upgrade/ownership replay is not certified.

## Production boundary

- No production credentials used.
- No production catalog extraction.
- No production schema changes, grants or migrations.
- No production restore/replay.
- PR #15 remains Draft and unmerged.
- Production recovery gate remains **NOT PASSED**.
