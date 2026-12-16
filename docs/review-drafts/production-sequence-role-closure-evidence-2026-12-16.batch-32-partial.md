# Production sequence definitions and inherited-role closure — batch 32 (partial)

- Capture date: 2026-12-16
- Project: `owvvimydkjsjlrmnzvdi`
- Branch: `fix/production-baseline-reconciliation`
- Source: read-only catalogue queries. No application rows queried; no production writes.

## Sequence catalogue query

```sql
select n.nspname schema_name,c.relname sequence_name,
       pg_get_userbyid(c.relowner) owner_name,
       format_type(s.seqtypid,null) data_type,
       s.seqstart,s.seqincrement,s.seqmin,s.seqmax,s.seqcache,s.seqcycle,
       pg_get_serial_sequence(format('%I.%I',tn.nspname,t.relname),a.attname) owned_by,
       coalesce(c.relacl::text,'<default ACL>') raw_acl
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
join pg_sequence s on s.seqrelid=c.oid
left join pg_depend d on d.classid='pg_class'::regclass and d.objid=c.oid
 and d.refclassid='pg_class'::regclass and d.deptype in ('a','i')
left join pg_class t on t.oid=d.refobjid
left join pg_namespace tn on tn.oid=t.relnamespace
left join pg_attribute a on a.attrelid=t.oid and a.attnum=d.refobjsubid
where c.relkind='S' and n.nspname in ('public','private')
order by n.nspname,c.relname;
```

## Returned sequences

All nine returned sequences are in `private`, owned by `postgres`, type bigint, start 1, increment 1, min 1, max 9223372036854775807, cache 1, cycle false.

| Sequence | Owned by | Raw ACL |
|---|---|---|
| analytics_events_id_seq | private.analytics_events.id | `{postgres=rwU/postgres}` |
| audit_events_id_seq | private.audit_events.id | `{postgres=rwU/postgres}` |
| club_financial_audit_id_seq | no owned column resolved | `<default ACL>` |
| club_record_audit_id_seq | no owned column resolved | `<default ACL>` |
| homepage_hero_audit_id_seq | no owned column resolved | `<default ACL>` |
| media_record_audit_id_seq | no owned column resolved | `<default ACL>` |
| sponsor_proposal_versions_id_seq | no owned column resolved | `<default ACL>` |
| sponsor_workspace_audit_id_seq | no owned column resolved | `<default ACL>` |
| tm_record_audit_id_seq | no owned column resolved | `<default ACL>` |

The two explicitly ACL'd sequences grant postgres SELECT, UPDATE and USAGE, non-grantable. The other seven use the default ACL. The query did not return any public sequence or sequence owned by a kp_* marketplace relation. Sequence current values were intentionally not queried.

## Recursive inherited-role paths

Query:

```sql
with recursive role_paths(member_oid, inherited_oid, path, depth) as (
 select m.member,m.roleid,array[m.member,m.roleid],1
 from pg_auth_members m where m.inherit_option
 union all
 select rp.member_oid,m.roleid,rp.path||m.roleid,rp.depth+1
 from role_paths rp join pg_auth_members m on m.member=rp.inherited_oid
 where m.inherit_option and not m.roleid=any(rp.path) and rp.depth<32
)
select distinct member_oid::regrole::text member_role,
       inherited_oid::regrole::text inherited_role,min(depth) min_depth
from role_paths group by member_oid,inherited_oid
order by 1,2;
```

Returned inherited paths (member => inherited role, shortest edge count):
- pg_monitor => pg_read_all_settings (1), pg_read_all_stats (1), pg_stat_scan_tables (1)
- postgres => anon (1), authenticated (1), authenticator (1), pg_create_subscription (1), pg_monitor (1), pg_read_all_data (1), pg_read_all_settings (2), pg_read_all_stats (2), pg_signal_backend (1), pg_stat_scan_tables (2), service_role (1), supabase_privileged_role (1)
- supabase_etl_admin => pg_monitor (1), pg_read_all_data (1), pg_read_all_settings (2), pg_read_all_stats (2), pg_stat_scan_tables (2), supabase_privileged_role (1)
- supabase_read_only_user => pg_monitor (1), pg_read_all_data (1), pg_read_all_settings (2), pg_read_all_stats (2), pg_stat_scan_tables (2)

The closure follows `inherit_option` edges, avoids cycles and caps recursion at 32. It is not a complete effective privilege matrix: SET ROLE paths, role attributes, PUBLIC grants, object ownership, schema privileges, RLS and function security semantics must also be evaluated.

## Limits

- Exact sequence DDL statements and independent `pg_dump --schema-only` comparison are not yet captured.
- Sequence grants inherited from default ACLs require effective-privilege reconciliation.
- Marketplace-specific external dependency closure and extension-owned objects remain outstanding.
- Default ACLs still require per-creator-role/per-object-class raw captures.
- No baseline replay or SHA-256 checksum is asserted.