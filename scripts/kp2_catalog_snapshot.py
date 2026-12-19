#!/usr/bin/env python3
"""Deterministic PostgreSQL catalog snapshot; deliberately not a DDL exporter yet.

Uses catalog visibility and pg_get_* definition functions only. It never selects
application rows, locks application tables, or reads sequence values.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

import psycopg

SQL = r"""
WITH
schemas AS (
  SELECT jsonb_build_object('kind','schema','name',n.nspname,
    'owner',pg_get_userbyid(n.nspowner),'acl',coalesce(nspacl::text,'{}'),
    'comment',obj_description(n.oid,'pg_namespace')) AS item
  FROM pg_namespace n
  WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
    AND nspname NOT IN ('auth','storage')
),
relations AS (
  SELECT jsonb_build_object('kind','relation','schema',n.nspname,'name',c.relname,
    'relkind',c.relkind,'persistence',c.relpersistence,'access_method',am.amname,'owner',pg_get_userbyid(c.relowner),
    'comment',obj_description(c.oid,'pg_class'),
    'rls_enabled',c.relrowsecurity,'rls_forced',c.relforcerowsecurity,
    'is_partition',c.relispartition,
    'partition_parent',CASE WHEN c.relispartition THEN (
      SELECT jsonb_build_object('schema',pn.nspname,'name',pc.relname)
      FROM pg_inherits inh JOIN pg_class pc ON pc.oid=inh.inhparent
      JOIN pg_namespace pn ON pn.oid=pc.relnamespace
      WHERE inh.inhrelid=c.oid
    ) END,
    'partition_bound',CASE WHEN c.relispartition THEN pg_get_expr(c.relpartbound,c.oid,true) END,
    'materialized_view_populated',CASE WHEN c.relkind='m' THEN c.relispopulated END,
    'partition_key',CASE WHEN c.relkind='p' THEN pg_get_partkeydef(c.oid) END,
    'view_definition',CASE WHEN c.relkind IN ('v','m') THEN pg_get_viewdef(c.oid,true) END,
    'acl',coalesce(c.relacl::text,'{}')) AS item
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  LEFT JOIN pg_am am ON am.oid=c.relam
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND c.relkind IN ('r','p','v','m','S','f')
),
columns AS (
  SELECT jsonb_build_object('kind','column','schema',n.nspname,'relation',c.relname,
    'ordinal',a.attnum,'name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
    'not_null',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid,true),
    'identity',a.attidentity,'generated',a.attgenerated,'collation',
    CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END,
    'comment',col_description(c.oid,a.attnum),'acl',coalesce(a.attacl::text,'{}')) AS item
  FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  LEFT JOIN pg_attrdef d ON d.adrelid=c.oid AND d.adnum=a.attnum
  WHERE a.attnum>0 AND NOT a.attisdropped
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
constraints AS (
  SELECT jsonb_build_object('kind','constraint','schema',n.nspname,
    'relation',c.relname,'name',con.conname,'type',con.contype,
    'definition',pg_get_constraintdef(con.oid,true),'validated',con.convalidated,
    'deferrable',con.condeferrable,'initially_deferred',con.condeferred) AS item
  FROM pg_constraint con JOIN pg_class c ON c.oid=con.conrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
indexes AS (
  SELECT jsonb_build_object('kind','index','schema',n.nspname,
    'table',t.relname,'name',i.relname,'definition',pg_get_indexdef(i.oid),
    'valid',x.indisvalid,'ready',x.indisready) AS item
  FROM pg_index x JOIN pg_class t ON t.oid=x.indrelid
  JOIN pg_class i ON i.oid=x.indexrelid
  JOIN pg_namespace n ON n.oid=t.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
routines AS (
  SELECT jsonb_build_object('kind','routine','schema',n.nspname,
    'name',p.proname,'identity_args',coalesce((
      SELECT string_agg(format_type(arg_type,NULL),', ' ORDER BY arg_order)
      FROM unnest(p.proargtypes) WITH ORDINALITY AS args(arg_type,arg_order)
    ),''),
    'return_type',format_type(p.prorettype,NULL),'routine_kind',p.prokind,
    'definition',pg_get_functiondef(p.oid),'language',l.lanname,
    'owner',pg_get_userbyid(p.proowner),'security_definer',p.prosecdef,
    'volatility',p.provolatile,'parallel',p.proparallel,'config',p.proconfig,
    'acl',coalesce(p.proacl::text,'{}')) AS item
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  JOIN pg_language l ON l.oid=p.prolang
  WHERE (
      (n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
       AND n.nspname NOT IN ('auth','storage'))
      OR EXISTS (SELECT 1 FROM pg_event_trigger et WHERE et.evtfoid=p.oid)
    )
    AND p.prokind IN ('f','p')
),
triggers AS (
  SELECT jsonb_build_object('kind','trigger','schema',n.nspname,
    'table',c.relname,'name',t.tgname,'definition',pg_get_triggerdef(t.oid,true),
    'enabled',t.tgenabled,'internal',t.tgisinternal) AS item
  FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE NOT t.tgisinternal AND n.nspname !~ '^pg_'
    AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
),
policies AS (
  SELECT jsonb_build_object('kind','policy','schema',n.nspname,
    'table',c.relname,'name',p.polname,'command',p.polcmd,
    'permissive',p.polpermissive,'roles',(SELECT jsonb_agg(coalesce(r.rolname,'PUBLIC') ORDER BY coalesce(r.rolname,'PUBLIC')) FROM unnest(p.polroles) pr(oid) LEFT JOIN pg_roles r ON r.oid=pr.oid),
    'using',pg_get_expr(p.polqual,p.polrelid,true),
    'check',pg_get_expr(p.polwithcheck,p.polrelid,true)) AS item
  FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
extensions AS (
  SELECT jsonb_build_object('kind','extension','name',e.extname,
    'version',e.extversion,'schema',n.nspname,'owner',pg_get_userbyid(e.extowner),
    'relocatable',e.extrelocatable) AS item
  FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace
),
types AS (
  SELECT jsonb_build_object('kind','type','schema',n.nspname,'name',t.typname,
    'owner',pg_get_userbyid(t.typowner),'type_kind',t.typtype,'acl',coalesce(t.typacl::text,'{}'),'definition',CASE
      WHEN t.typtype='e' THEN (SELECT jsonb_agg(en.enumlabel ORDER BY en.enumsortorder)
                               FROM pg_enum en WHERE en.enumtypid=t.oid)
      WHEN t.typtype='d' THEN jsonb_build_object('base',format_type(t.typbasetype,t.typtypmod),
          'not_null',t.typnotnull,'default',t.typdefault,
          'domain_constraints',(SELECT jsonb_agg(jsonb_build_object('name',dc.conname,'definition',pg_get_constraintdef(dc.oid,true)) ORDER BY dc.conname) FROM pg_constraint dc WHERE dc.contypid=t.oid))
      WHEN t.typtype='c' THEN (
        SELECT coalesce(jsonb_agg(jsonb_build_object('name',a.attname,
          'type',format_type(a.atttypid,a.atttypmod),
          'collation',CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END)
          ORDER BY a.attnum),'[]'::jsonb)
        FROM pg_attribute a
        WHERE a.attrelid=t.typrelid AND a.attnum>0 AND NOT a.attisdropped
      )
      ELSE jsonb_build_object('base',format_type(t.typbasetype,t.typtypmod),
          'category',t.typcategory) END) AS item
  FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND (t.typtype IN ('e','d') OR (t.typtype='c' AND EXISTS (SELECT 1 FROM pg_class tc WHERE tc.oid=t.typrelid AND tc.relkind='c')))
),
sequences AS (
  SELECT jsonb_build_object('kind','sequence','schema',n.nspname,'name',c.relname,
    'owner',pg_get_userbyid(c.relowner),'acl',coalesce(c.relacl::text,'{}'),'data_type',format_type(q.seqtypid,NULL),'start',q.seqstart,'increment',q.seqincrement,
    'min',q.seqmin,'max',q.seqmax,'cache',q.seqcache,'cycle',q.seqcycle,
    'owned_by', (SELECT jsonb_build_object('schema',tn.nspname,'table',tc.relname,'column',ta.attname,'dependency_type',d.deptype)
      FROM pg_depend d JOIN pg_class tc ON tc.oid=d.refobjid
      JOIN pg_namespace tn ON tn.oid=tc.relnamespace
      JOIN pg_attribute ta ON ta.attrelid=tc.oid AND ta.attnum=d.refobjsubid
      WHERE d.classid='pg_class'::regclass AND d.objid=c.oid
        AND d.refclassid='pg_class'::regclass AND d.deptype IN ('a','i')
      ORDER BY d.deptype LIMIT 1)) AS item
  FROM pg_sequence q JOIN pg_class c ON c.oid=q.seqrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
roles AS (
  -- Role passwords and verifiers are deliberately never exported.
  -- Attributes are catalog metadata needed for a later fail-closed role plan.
  SELECT jsonb_build_object('kind','role','name',r.rolname,
    'superuser',r.rolsuper,'inherit',r.rolinherit,
    'create_role',r.rolcreaterole,'create_database',r.rolcreatedb,
    'can_login',r.rolcanlogin,'replication',r.rolreplication,
    'bypass_rls',r.rolbypassrls,'connection_limit',r.rolconnlimit,
    'settings',coalesce(to_jsonb(r.rolconfig),'[]'::jsonb)) AS item
  FROM pg_roles r
),
privileges AS (
  -- Expand ACL arrays into OID-independent grant records. NULL grantee means PUBLIC.
  SELECT jsonb_build_object('kind','privilege','object_type',x.objtype,
    'schema',x.schema_name,'object_name',x.object_name,'subobject',x.subobject,
    'grantee',CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE gr.rolname END,
    'grantor',grantor.rolname,'privilege',a.privilege_type,
    'grantable',a.is_grantable) AS item
  FROM (
    SELECT 'schema'::text AS objtype,n.nspname AS schema_name,n.nspname AS object_name,
      NULL::text AS subobject,n.nspacl AS acl FROM pg_namespace n
      WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
        AND n.nspname NOT IN ('auth','storage')
    UNION ALL
    SELECT CASE c.relkind WHEN 'S' THEN 'sequence' ELSE 'relation' END,
      n.nspname,c.relname,NULL::text,c.relacl
    FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
      AND n.nspname NOT IN ('auth','storage') AND c.relkind IN ('r','p','v','m','S','f')
    UNION ALL
    SELECT 'column',n.nspname,c.relname,a.attname,a.attacl
    FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE a.attnum>0 AND NOT a.attisdropped AND a.attacl IS NOT NULL
      AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
      AND n.nspname NOT IN ('auth','storage')
    UNION ALL
    SELECT 'type',n.nspname,t.typname,NULL::text,t.typacl
    FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace
    WHERE t.typacl IS NOT NULL AND n.nspname !~ '^pg_'
      AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
    UNION ALL
    SELECT 'routine',n.nspname,p.proname,pg_get_function_identity_arguments(p.oid),p.proacl
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE p.proacl IS NOT NULL AND (
      (n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
       AND n.nspname NOT IN ('auth','storage'))
      OR EXISTS (SELECT 1 FROM pg_event_trigger et WHERE et.evtfoid=p.oid)
    )
    UNION ALL
    -- Database ACLs are expanded to the same OID-independent grant contract.
    -- acldefault preserves the implicit owner grants when datacl is NULL.
    SELECT 'database',NULL::text,d.datname,NULL::text,
      coalesce(d.datacl,acldefault('d',d.datdba))
    FROM pg_database d
    WHERE d.datname=current_database()
  ) x
  CROSS JOIN LATERAL aclexplode(x.acl) a
  LEFT JOIN pg_roles gr ON gr.oid=a.grantee
  LEFT JOIN pg_roles grantor ON grantor.oid=a.grantor
),
role_memberships AS (
  SELECT jsonb_build_object('kind','role_membership','granted_role',gr.rolname,
    'member',mb.rolname,'grantor',go.rolname,'admin_option',m.admin_option,
    'inherit_option',m.inherit_option,'set_option',m.set_option) AS item
  FROM pg_auth_members m
  JOIN pg_roles gr ON gr.oid=m.roleid
  JOIN pg_roles mb ON mb.oid=m.member
  JOIN pg_roles go ON go.oid=m.grantor
),
default_acls AS (
  -- One OID-independent record per explicit default-privilege ACL grant.
  -- The ACL owner is retained separately from the exact recorded grantor.
  SELECT jsonb_build_object('kind','default_acl',
    'schema',CASE WHEN d.defaclnamespace=0 THEN NULL ELSE n.nspname END,
    'owner',pg_get_userbyid(d.defaclrole),
    'object_type',d.defaclobjtype,
    'grantee',CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE gr.rolname END,
    'grantor',go.rolname,
    'privilege',a.privilege_type,
    'grantable',a.is_grantable) AS item
  FROM pg_default_acl d
  LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) a
  LEFT JOIN pg_roles gr ON gr.oid=a.grantee
  LEFT JOIN pg_roles go ON go.oid=a.grantor
),
database_acl AS (
  SELECT jsonb_build_object('kind','database_acl','name',datname,
    'owner',pg_get_userbyid(datdba),'acl',coalesce(datacl::text,'{}')) AS item
  FROM pg_database WHERE datname=current_database()
),
parameter_acls AS (
  SELECT jsonb_build_object('kind','parameter_acl','parameter',p.parname,
    'grantee',CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE gr.rolname END,
    'grantor',go.rolname,'privilege',a.privilege_type,
    'grantable',a.is_grantable) AS item
  FROM pg_parameter_acl p
  CROSS JOIN LATERAL aclexplode(p.paracl) a
  LEFT JOIN pg_roles gr ON gr.oid=a.grantee
  LEFT JOIN pg_roles go ON go.oid=a.grantor
  WHERE p.paracl IS NOT NULL
),
comments AS (
  SELECT jsonb_build_object('kind','comment','object_type',obj.type,
    'schema',obj.schema,'name',obj.name,'description',d.description) AS item
  FROM pg_description d
  CROSS JOIN LATERAL pg_identify_object(d.classoid,d.objoid,d.objsubid) obj
  WHERE d.objsubid=0
    AND obj.type IN ('schema','language','access method','extension')
    AND (obj.type <> 'schema' OR obj.name NOT IN ('pg_catalog','pg_toast','information_schema'))
  UNION ALL
  SELECT jsonb_build_object('kind','comment','object_type','database',
    'name',db.datname,'description',s.description) AS item
  FROM pg_shdescription s
  JOIN pg_database db ON s.classoid='pg_database'::regclass AND s.objoid=db.oid
  WHERE db.datname=current_database()
  UNION ALL
  SELECT jsonb_build_object('kind','comment','object_type','role',
    'name',r.rolname,'description',s.description) AS item
  FROM pg_shdescription s
  JOIN pg_roles r ON s.classoid='pg_authid'::regclass AND s.objoid=r.oid
),
event_triggers AS (
  SELECT jsonb_build_object('kind','event_trigger','name',e.evtname,
    'event',e.evtevent,'enabled',e.evtenabled,'tags',CASE WHEN e.evttags IS NULL THEN NULL::text[] ELSE ARRAY(SELECT unnest(e.evttags) ORDER BY 1) END,
    'owner',pg_get_userbyid(e.evtowner),
    'function_schema',pn.nspname,'function_name',p.proname,
    'function_identity_args',pg_get_function_identity_arguments(p.oid)) AS item
  FROM pg_event_trigger e
  JOIN pg_proc p ON p.oid=e.evtfoid
  JOIN pg_namespace pn ON pn.oid=p.pronamespace
),
event_trigger_inventory AS (
  SELECT jsonb_build_object('kind','event_trigger_inventory',
    'complete',true,'count',count(*)::integer) AS item
  FROM pg_event_trigger
),
access_methods AS (
  SELECT DISTINCT jsonb_build_object('kind','access_method','name',am.amname,
    'type',am.amtype,
    'handler',CASE WHEN am.amhandler=0 THEN NULL ELSE am.amhandler::regprocedure::text END) AS item
  FROM pg_am am
  WHERE EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE c.relam=am.oid AND c.relkind IN ('r','p','i','I')
      AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
      AND n.nspname NOT IN ('auth','storage')
  )
),
unsupported_catalog AS (
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','aggregate_or_window_routine',
    'identity',n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')',
    'reason','pg_proc.prokind=' || p.prokind::text) AS item
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE p.prokind IN ('a','w')
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d
      WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid
        AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','custom_base_range_multirange_or_pseudo_type',
    'identity',n.nspname || '.' || t.typname,
    'reason','pg_type.typtype=' || t.typtype::text) AS item
  FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace
  WHERE t.typtype IN ('b','r','m','p') AND t.typelem=0
    AND t.typrelid=0
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d
      WHERE d.classid='pg_type'::regclass AND d.objid=t.oid
        AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','foreign_table','identity',n.nspname || '.' || c.relname,
    'reason','foreign table DDL is not supported') AS item
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE c.relkind='f' AND n.nspname !~ '^pg_'
    AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','rewrite_rule','identity',n.nspname || '.' || c.relname || '.' || r.rulename,
    'reason','user rewrite rules are not supported') AS item
  FROM pg_rewrite r JOIN pg_class c ON c.oid=r.ev_class
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE r.rulename <> '_RETURN' AND n.nspname !~ '^pg_'
    AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','foreign_data_wrapper','identity',fdw.fdwname,
    'reason','foreign data wrapper DDL is not supported') AS item
  FROM pg_foreign_data_wrapper fdw
  WHERE NOT EXISTS (SELECT 1 FROM pg_depend d
    WHERE d.classid='pg_foreign_data_wrapper'::regclass AND d.objid=fdw.oid
      AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','foreign_server','identity',srv.srvname,
    'reason','foreign server DDL is not supported') AS item
  FROM pg_foreign_server srv
  WHERE NOT EXISTS (SELECT 1 FROM pg_depend d
    WHERE d.classid='pg_foreign_server'::regclass AND d.objid=srv.oid
      AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog',
    'family','publication','identity',p.pubname,
    'reason','publication DDL is not supported') AS item
  FROM pg_publication p
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','collation',
    'identity',n.nspname || '.' || c.collname,'reason','user-defined collation semantics are not reconstructed') AS item
  FROM pg_collation c JOIN pg_namespace n ON n.oid=c.collnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_collation'::regclass
      AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','conversion',
    'identity',n.nspname || '.' || c.conname,'reason','user-defined conversion DDL is not reconstructed') AS item
  FROM pg_conversion c JOIN pg_namespace n ON n.oid=c.connamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_conversion'::regclass
      AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','operator',
    'identity',pg_describe_object('pg_operator'::regclass,o.oid,0),
    'reason','user-defined operators are not reconstructed') AS item
  FROM pg_operator o JOIN pg_namespace n ON n.oid=o.oprnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_operator'::regclass
      AND d.objid=o.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','operator_class',
    'identity',pg_describe_object('pg_opclass'::regclass,o.oid,0),
    'reason','user-defined operator classes are not reconstructed') AS item
  FROM pg_opclass o JOIN pg_namespace n ON n.oid=o.opcnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_opclass'::regclass
      AND d.objid=o.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','operator_family',
    'identity',pg_describe_object('pg_opfamily'::regclass,o.oid,0),
    'reason','user-defined operator families are not reconstructed') AS item
  FROM pg_opfamily o JOIN pg_namespace n ON n.oid=o.opfnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_opfamily'::regclass
      AND d.objid=o.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','text_search_object',
    'identity',pg_describe_object('pg_ts_parser'::regclass,p.oid,0),
    'reason','user-defined text search parsers are not reconstructed') AS item
  FROM pg_ts_parser p JOIN pg_namespace n ON n.oid=p.prsnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_ts_parser'::regclass
      AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','text_search_object',
    'identity',pg_describe_object('pg_ts_template'::regclass,t.oid,0),
    'reason','user-defined text search templates are not reconstructed') AS item
  FROM pg_ts_template t JOIN pg_namespace n ON n.oid=t.tmplnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_ts_template'::regclass
      AND d.objid=t.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','text_search_object',
    'identity',pg_describe_object('pg_ts_dict'::regclass,d.oid,0),
    'reason','user-defined text search dictionaries are not reconstructed') AS item
  FROM pg_ts_dict d JOIN pg_namespace n ON n.oid=d.dictnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend x WHERE x.classid='pg_ts_dict'::regclass
      AND x.objid=d.oid AND x.refclassid='pg_extension'::regclass AND x.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','text_search_object',
    'identity',pg_describe_object('pg_ts_config'::regclass,c.oid,0),
    'reason','user-defined text search configurations are not reconstructed') AS item
  FROM pg_ts_config c JOIN pg_namespace n ON n.oid=c.cfgnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_ts_config'::regclass
      AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','extended_statistics',
    'identity',pg_describe_object('pg_statistic_ext'::regclass,s.oid,0),
    'reason','extended statistics objects are not reconstructed') AS item
  FROM pg_statistic_ext s JOIN pg_namespace n ON n.oid=s.stxnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_statistic_ext'::regclass
      AND d.objid=s.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','procedural_language',
    'identity',l.lanname,'reason','non-extension procedural languages are not reconstructed') AS item
  FROM pg_language l
  WHERE l.lanispl AND NOT EXISTS (SELECT 1 FROM pg_depend d
    WHERE d.classid='pg_language'::regclass AND d.objid=l.oid
      AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','subscription',
    'identity',s.subname,'reason','subscription connection settings and replication state are not exported') AS item
  FROM pg_subscription s
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','large_object',
    'identity',l.oid::text,'reason','large-object metadata and binary contents are not included') AS item
  FROM pg_largeobject_metadata l
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','security_label',
    'identity',pg_identify_object(s.classoid,s.objoid,s.objsubid),
    'reason','security labels are not reconstructed') AS item
  FROM pg_seclabel s
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','shared_security_label',
    'identity',pg_identify_object(s.classoid,s.objoid,0),
    'reason','shared-object security labels are not reconstructed') AS item
  FROM pg_shseclabel s
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','shared_object_comment',
    'identity',pg_identify_object(s.classoid,s.objoid,0),
    'reason','comments on shared object families other than database and role are not reconstructed') AS item
  FROM pg_shdescription s
  WHERE s.classoid NOT IN ('pg_database'::regclass,'pg_authid'::regclass)
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','object_comment',
    'identity',obj.identity,
    'reason','comments on this object family are not reconstructed') AS item
  FROM pg_description d
  CROSS JOIN LATERAL pg_identify_object(d.classoid,d.objoid,d.objsubid) obj
  WHERE d.objsubid=0
    AND obj.type NOT IN ('table','view','materialized view','sequence',
      'schema','language','access method','extension')
    AND obj.schema IS NOT NULL
    AND obj.schema !~ '^pg_' AND obj.schema <> 'information_schema'
    AND obj.schema NOT IN ('auth','storage')
    AND NOT EXISTS (SELECT 1 FROM pg_depend dep
      WHERE dep.classid=d.classoid AND dep.objid=d.objoid
        AND dep.refclassid='pg_extension'::regclass AND dep.deptype='e')
  UNION ALL
  SELECT jsonb_build_object('kind','unsupported_catalog','family','custom_table_inheritance',
    'identity',pg_describe_object('pg_class'::regclass,i.inhrelid,0),
    'reason','non-partition table inheritance is not reconstructed') AS item
  FROM pg_inherits i
  JOIN pg_class child ON child.oid=i.inhrelid
  JOIN pg_class parent ON parent.oid=i.inhparent
  JOIN pg_namespace n ON n.oid=child.relnamespace
  WHERE child.relispartition IS FALSE AND parent.relispartition IS FALSE
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
),
captured_objects AS (
  SELECT 'pg_namespace'::regclass AS classid, n.oid AS objid, 0::int AS objsubid
  FROM pg_namespace n
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_class'::regclass, c.oid, 0
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND c.relkind IN ('r','p','v','m','S','f','i','I','c')
  UNION ALL
  SELECT 'pg_class'::regclass, a.attrelid, a.attnum
  FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE a.attnum>0 AND NOT a.attisdropped
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_constraint'::regclass, con.oid, 0
  FROM pg_constraint con
  LEFT JOIN pg_class c ON c.oid=con.conrelid
  LEFT JOIN pg_type t ON t.oid=con.contypid
  LEFT JOIN pg_namespace n ON n.oid=coalesce(c.relnamespace,t.typnamespace)
  WHERE n.nspname IS NOT NULL AND n.nspname !~ '^pg_'
    AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_proc'::regclass, p.oid, 0
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE (
    (n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
     AND n.nspname NOT IN ('auth','storage'))
    OR EXISTS (SELECT 1 FROM pg_event_trigger et WHERE et.evtfoid=p.oid)
  )
  UNION ALL
  SELECT 'pg_operator'::regclass, o.oid, 0
  FROM pg_operator o JOIN pg_namespace n ON n.oid=o.oprnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_opclass'::regclass, o.oid, 0
  FROM pg_opclass o JOIN pg_namespace n ON n.oid=o.opcnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_opfamily'::regclass, o.oid, 0
  FROM pg_opfamily o JOIN pg_namespace n ON n.oid=o.opfnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_collation'::regclass, o.oid, 0
  FROM pg_collation o JOIN pg_namespace n ON n.oid=o.collnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_conversion'::regclass, o.oid, 0
  FROM pg_conversion o JOIN pg_namespace n ON n.oid=o.connamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_ts_config'::regclass, o.oid, 0
  FROM pg_ts_config o JOIN pg_namespace n ON n.oid=o.cfgnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_ts_dict'::regclass, o.oid, 0
  FROM pg_ts_dict o JOIN pg_namespace n ON n.oid=o.dictnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_ts_parser'::regclass, o.oid, 0
  FROM pg_ts_parser o JOIN pg_namespace n ON n.oid=o.prsnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_ts_template'::regclass, o.oid, 0
  FROM pg_ts_template o JOIN pg_namespace n ON n.oid=o.tmplnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_transform'::regclass, o.oid, 0 FROM pg_transform o
  UNION ALL
  SELECT 'pg_cast'::regclass, o.oid, 0 FROM pg_cast o
  UNION ALL
  SELECT 'pg_foreign_data_wrapper'::regclass, o.oid, 0 FROM pg_foreign_data_wrapper o
  UNION ALL
  SELECT 'pg_foreign_server'::regclass, o.oid, 0 FROM pg_foreign_server o
  UNION ALL
  SELECT 'pg_publication'::regclass, o.oid, 0 FROM pg_publication o
  UNION ALL
  SELECT 'pg_subscription'::regclass, o.oid, 0 FROM pg_subscription o
  UNION ALL
  SELECT 'pg_parameter_acl'::regclass, o.oid, 0 FROM pg_parameter_acl o
  UNION ALL
  SELECT 'pg_largeobject_metadata'::regclass, o.oid, 0 FROM pg_largeobject_metadata o
  UNION ALL
  SELECT 'pg_type'::regclass, t.oid, 0
  FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_am'::regclass, am.oid, 0
  FROM pg_am am
  WHERE EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE c.relam=am.oid AND c.relkind IN ('r','p','i','I')
      AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
      AND n.nspname NOT IN ('auth','storage')
  )
  UNION ALL
  SELECT 'pg_extension'::regclass, e.oid, 0 FROM pg_extension e
  UNION ALL
  SELECT 'pg_language'::regclass, l.oid, 0 FROM pg_language l
  UNION ALL
  SELECT 'pg_trigger'::regclass, t.oid, 0
  FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE NOT t.tgisinternal AND n.nspname !~ '^pg_'
    AND n.nspname <> 'information_schema' AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_policy'::regclass, p.oid, 0
  FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
  UNION ALL
  SELECT 'pg_event_trigger'::regclass, e.oid, 0 FROM pg_event_trigger e
  UNION ALL
  -- Extension membership itself is authoritative endpoint evidence for
  -- extension-owned catalog families that have no standalone KP2 DDL.
  SELECT d.classid, d.objid, d.objsubid
  FROM pg_depend d
  WHERE d.refclassid='pg_extension'::regclass AND d.deptype='e'
),
dependencies AS (
  SELECT jsonb_build_object('kind','dependency',
    'object_type',obj.type,'object_schema',obj.schema,'object_name',obj.name,
    'object_identity',obj.identity,'object_sub_id',d.objsubid,
    'referenced_type',ref.type,'referenced_schema',ref.schema,
    'referenced_name',ref.name,'referenced_identity',ref.identity,
    'referenced_sub_id',d.refobjsubid,'dependency_type',d.deptype,
    'object_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid=d.classid AND c.objid=d.objid AND c.objsubid=d.objsubid),
    'referenced_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid=d.refclassid AND c.objid=d.refobjid AND c.objsubid=d.refobjsubid)) AS item
  FROM pg_depend d
  CROSS JOIN LATERAL pg_identify_object(d.classid,d.objid,d.objsubid) obj
  CROSS JOIN LATERAL pg_identify_object(d.refclassid,d.refobjid,d.refobjsubid) ref
  WHERE d.deptype IN ('n','a','i','e')
    AND (obj.schema IS NOT NULL OR obj.type IN ('event trigger','extension','access method')
      OR (d.deptype='e' AND d.refclassid='pg_extension'::regclass))
    AND (obj.schema IS NULL OR (
      obj.schema !~ '^pg_' AND obj.schema <> 'information_schema'
      AND obj.schema NOT IN ('auth','storage')))
    AND (coalesce(ref.schema,'') NOT IN ('auth','storage') OR obj.type='event trigger')
  UNION ALL
  -- A view's executable definition is stored as the _RETURN rewrite rule.
  -- Project those pg_rewrite dependencies onto the captured view relation so
  -- the DDL scheduler knows every referenced table/column/function/type must
  -- exist before CREATE VIEW / CREATE MATERIALIZED VIEW.
  SELECT jsonb_build_object('kind','dependency',
    'object_type',view_obj.type,'object_schema',view_obj.schema,
    'object_name',view_obj.name,'object_identity',view_obj.identity,
    'object_sub_id',0,
    'referenced_type',ref.type,'referenced_schema',ref.schema,
    'referenced_name',ref.name,'referenced_identity',ref.identity,
    'referenced_sub_id',d.refobjsubid,'dependency_type',d.deptype,
    'object_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid='pg_class'::regclass AND c.objid=r.ev_class AND c.objsubid=0),
    'referenced_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid=d.refclassid AND c.objid=d.refobjid AND c.objsubid=d.refobjsubid)) AS item
  FROM pg_depend d
  JOIN pg_rewrite r ON d.classid='pg_rewrite'::regclass AND r.oid=d.objid
  JOIN pg_class v ON v.oid=r.ev_class
  JOIN pg_namespace vn ON vn.oid=v.relnamespace
  CROSS JOIN LATERAL pg_identify_object('pg_class'::regclass,v.oid,0) view_obj
  CROSS JOIN LATERAL pg_identify_object(d.refclassid,d.refobjid,d.refobjsubid) ref
  WHERE r.rulename='_RETURN' AND v.relkind IN ('v','m')
    AND d.deptype='n'
    AND vn.nspname !~ '^pg_' AND vn.nspname <> 'information_schema'
    AND vn.nspname NOT IN ('auth','storage')
    AND coalesce(ref.schema,'') NOT IN ('auth','storage')
  UNION ALL
  -- Column DEFAULT expressions are stored in pg_attrdef. Project their
  -- dependencies onto the owning table column so referenced functions and
  -- sequences are installed before the atomic CREATE TABLE statement.
  SELECT jsonb_build_object('kind','dependency',
    'object_type',column_obj.type,'object_schema',column_obj.schema,
    'object_name',column_obj.name,'object_identity',column_obj.identity,
    'object_sub_id',a.attnum,
    'referenced_type',ref.type,'referenced_schema',ref.schema,
    'referenced_name',ref.name,'referenced_identity',ref.identity,
    'referenced_sub_id',d.refobjsubid,'dependency_type',d.deptype,
    'dependency_source','column_default',
    'object_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid='pg_class'::regclass AND c.objid=ad.adrelid AND c.objsubid=a.attnum),
    'referenced_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid=d.refclassid AND c.objid=d.refobjid AND c.objsubid=d.refobjsubid)) AS item
  FROM pg_depend d
  JOIN pg_attrdef ad ON d.classid='pg_attrdef'::regclass AND d.objid=ad.oid
  JOIN pg_class c ON c.oid=ad.adrelid
  JOIN pg_attribute a ON a.attrelid=ad.adrelid AND a.attnum=ad.adnum
  JOIN pg_namespace n ON n.oid=c.relnamespace
  CROSS JOIN LATERAL pg_identify_object('pg_class'::regclass,c.oid,a.attnum) column_obj
  CROSS JOIN LATERAL pg_identify_object(d.refclassid,d.refobjid,d.refobjsubid) ref
  WHERE d.deptype='n' AND c.relkind IN ('r','p')
    AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
    AND n.nspname NOT IN ('auth','storage')
    AND coalesce(ref.schema,'') NOT IN ('auth','storage')
  UNION ALL
  -- PostgreSQL stores the referenced unique index OID on FK constraints.
  -- Promote that semantic prerequisite to a normal ordering edge so the
  -- referenced key is created before the foreign-key constraint.
  SELECT jsonb_build_object('kind','dependency',
    'object_type','table constraint','object_schema',fkn.nspname,
    'object_name',fk.conname,'object_identity',fk_obj.identity,'object_sub_id',0,
    'referenced_type','index','referenced_schema',idxn.nspname,
    'referenced_name',idx.relname,'referenced_identity',idx_obj.identity,
    'referenced_sub_id',0,'dependency_type','n',
    'dependency_source','foreign_key_referenced_index',
    'object_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid='pg_constraint'::regclass AND c.objid=fk.oid AND c.objsubid=0),
    'referenced_captured',EXISTS (SELECT 1 FROM captured_objects c
      WHERE c.classid='pg_class'::regclass AND c.objid=idx.oid AND c.objsubid=0)) AS item
  FROM pg_constraint fk
  JOIN pg_namespace fkn ON fkn.oid=fk.connamespace
  JOIN pg_class idx ON idx.oid=fk.conindid
  JOIN pg_namespace idxn ON idxn.oid=idx.relnamespace
  CROSS JOIN LATERAL pg_identify_object('pg_constraint'::regclass,fk.oid,0) fk_obj
  CROSS JOIN LATERAL pg_identify_object('pg_class'::regclass,idx.oid,0) idx_obj
  WHERE fk.contype='f' AND fk.conindid<>0
    AND NOT EXISTS (
      SELECT 1 FROM pg_depend d
      WHERE d.classid='pg_constraint'::regclass AND d.objid=fk.oid
        AND d.refclassid='pg_class'::regclass AND d.refobjid=idx.oid
        AND d.deptype='n'
    )
)
SELECT item FROM (
  SELECT item FROM schemas UNION ALL SELECT item FROM relations
  UNION ALL SELECT item FROM columns UNION ALL SELECT item FROM constraints
  UNION ALL SELECT item FROM indexes UNION ALL SELECT item FROM routines
  UNION ALL SELECT item FROM triggers UNION ALL SELECT item FROM policies
  UNION ALL SELECT item FROM extensions UNION ALL SELECT item FROM types
  UNION ALL SELECT item FROM sequences UNION ALL SELECT item FROM roles
  UNION ALL SELECT item FROM role_memberships
  UNION ALL SELECT item FROM privileges
  UNION ALL SELECT item FROM default_acls UNION ALL SELECT item FROM database_acl
  UNION ALL SELECT item FROM parameter_acls
  UNION ALL SELECT item FROM comments
  UNION ALL SELECT item FROM event_triggers
  UNION ALL SELECT item FROM event_trigger_inventory
  UNION ALL SELECT item FROM access_methods
  UNION ALL SELECT item FROM unsupported_catalog
  UNION ALL SELECT item FROM dependencies
  UNION ALL SELECT jsonb_build_object('kind','snapshot_manifest','format_version',1,
    'scope','full_catalog','complete_families',ARRAY['schema','relation','column','constraint','index',
      'routine','trigger','policy','extension','type','sequence','role',
      'role_membership','privilege','default_acl','database_acl','parameter_acl','comment','event_trigger',
      'dependency','unsupported_catalog','access_method']::text[]) AS item
) s
ORDER BY item->>'kind', item::text;
"""

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", required=True)
    parser.add_argument("--exclude-schema", action="append", default=[])
    parser.add_argument(
        "--managed-role", action="append", default=[],
        help="Exact role name to create on restore; repeatable and intended for controlled fixtures.",
    )
    args = parser.parse_args()
    output_path = Path(args.output)
    temporary_output = output_path.with_name(output_path.name + ".tmp")
    # A failed invocation must never leave stale evidence from an earlier run.
    output_path.unlink(missing_ok=True)
    temporary_output.unlink(missing_ok=True)
    dsn = os.environ.get("DATABASE_URL")
    if not dsn:
        parser.error("DATABASE_URL must be supplied through the environment")
    with psycopg.connect(dsn, autocommit=True, connect_timeout=15,
                         options="-c default_transaction_read_only=on") as conn:
        with conn.cursor() as cur:
            # Refuse to snapshot unless this is a direct login session under a
            # non-privileged identity. The catalog exporter reads metadata only;
            # broad data-reader memberships and write grants are unnecessary.
            cur.execute("""
                SELECT
                  current_user,
                  session_user,
                  r.rolcanlogin,
                  r.rolsuper,
                  r.rolcreatedb,
                  r.rolcreaterole,
                  r.rolreplication,
                  r.rolbypassrls,
                  EXISTS (
                    SELECT 1 FROM pg_roles x
                    WHERE x.rolname = 'pg_read_all_data'
                      AND pg_has_role(current_user, x.oid, 'MEMBER')
                  ) AS member_pg_read_all_data,
                  EXISTS (
                    SELECT 1 FROM pg_roles x
                    WHERE x.rolname = 'pg_write_all_data'
                      AND pg_has_role(current_user, x.oid, 'MEMBER')
                  ) AS member_pg_write_all_data,
                  (
                    SELECT count(*)
                    FROM pg_roles x
                    WHERE x.oid <> (SELECT oid FROM pg_roles WHERE rolname = current_user)
                      AND pg_has_role(current_user, x.oid, 'MEMBER')
                  ) AS inherited_membership_count,
                  (
                    SELECT count(*)
                    FROM pg_namespace n
                    WHERE n.nspname !~ '^pg_'
                      AND n.nspname <> 'information_schema'
                      AND has_schema_privilege(current_user, n.oid, 'CREATE')
                  ) AS creatable_schema_count,
                  has_database_privilege(current_user, current_database(), 'CREATE')
                    AS can_create_database,
                  (
                    SELECT count(*)
                    FROM pg_class c
                    JOIN pg_namespace n ON n.oid = c.relnamespace
                    WHERE c.relkind IN ('r','p','v','m','f')
                      AND n.nspname !~ '^pg_'
                      AND n.nspname <> 'information_schema'
                      AND (
                        has_table_privilege(current_user, c.oid, 'INSERT')
                        OR has_table_privilege(current_user, c.oid, 'UPDATE')
                        OR has_table_privilege(current_user, c.oid, 'DELETE')
                        OR has_table_privilege(current_user, c.oid, 'TRUNCATE')
                        OR has_table_privilege(current_user, c.oid, 'REFERENCES')
                        OR has_table_privilege(current_user, c.oid, 'TRIGGER')
                        OR has_table_privilege(current_user, c.oid, 'MAINTAIN')
                      )
                  ) AS writable_relation_count,
                  (
                    SELECT count(*)
                    FROM pg_class c
                    JOIN pg_namespace n ON n.oid = c.relnamespace
                    WHERE c.relkind = 'S'
                      AND n.nspname !~ '^pg_'
                      AND n.nspname <> 'information_schema'
                      AND (
                        has_sequence_privilege(current_user, c.oid, 'USAGE')
                        OR has_sequence_privilege(current_user, c.oid, 'UPDATE')
                      )
                  ) AS writable_sequence_count
                FROM pg_roles r
                WHERE r.rolname = current_user
            """)
            identity = cur.fetchone()
            if identity is None:
                raise RuntimeError("connected identity is absent from pg_roles")
            (current_user, session_user, can_login, is_superuser, can_createdb,
             can_createrole, can_replicate, bypass_rls, read_all_data,
             write_all_data, inherited_memberships, creatable_schemas,
             can_create_database, writable_relations, writable_sequences) = identity
            failures = []
            if current_user != session_user:
                failures.append("current_user differs from session_user (not a direct login identity)")
            if not can_login:
                failures.append("connected role is not LOGIN-enabled")
            if any((is_superuser, can_createdb, can_createrole, can_replicate, bypass_rls)):
                failures.append("connected role has a privileged role attribute")
            if read_all_data or write_all_data:
                failures.append("connected role inherits pg_read_all_data or pg_write_all_data")
            if inherited_memberships:
                failures.append(
                    f"connected role has inherited/direct role memberships ({inherited_memberships})"
                )
            if creatable_schemas or can_create_database:
                failures.append(
                    "connected role can create schemas or databases "
                    f"(schemas={creatable_schemas}, database={can_create_database})"
                )
            if writable_relations or writable_sequences:
                failures.append(
                    f"connected role has write-capable or DDL-capable object privileges "
                    f"(relations={writable_relations}, sequences={writable_sequences})"
                )
            if failures:
                raise RuntimeError("unsafe catalog extraction identity: " + "; ".join(failures))
            cur.execute("SHOW server_version_num")
            version = cur.fetchone()[0]
            if int(version) != 170011:
                raise RuntimeError(f"expected PostgreSQL 17.11 (170011), got server_version_num={version}")
            cur.execute("BEGIN READ ONLY")
            cur.execute(SQL)
            rows = [row[0] for row in cur.fetchall()]
            cur.execute("ROLLBACK")
    excluded = set(args.exclude_schema)
    if excluded:
        rows = [r for r in rows if r.get("schema") not in excluded]
    managed = set(args.managed_role)
    found_roles = {r.get("name") for r in rows if r.get("kind") == "role"}
    missing = managed - found_roles
    if missing:
        raise RuntimeError("requested managed roles absent from snapshot: " + ", ".join(sorted(missing)))
    for row in rows:
        if row.get("kind") == "role":
            row["managed"] = row["name"] in managed
    payload = b"".join((json.dumps(r, sort_keys=True, separators=(",", ":"))+"\n").encode() for r in rows)
    temporary_output.write_bytes(payload)
    os.replace(temporary_output, output_path)
    digest = hashlib.sha256(payload).hexdigest()
    print(f"identity_role={current_user}")
    print(f"server_version_num={version}")
    print(f"catalog_records={len(rows)}")
    print(f"sha256={digest}")
    return 0

if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"catalog snapshot failed: {exc}", file=sys.stderr)
        raise
