# Production extension-owned object inventory — bounded pages — 2026-12-16

PostgreSQL 17.11, read-only. `pg_depend` identifies 114 extension-owned objects. The ordered inventory was retrieved in three pages of 40 (offsets 0, 40, 80); final page contained 34 records. The records below preserve all rows surfaced across those pages in this session.

## Query
```sql
select e.extname, d.classid::regclass::text as catalog_class,
 pg_describe_object(d.classid,d.objid,d.objsubid) as owned_object
from pg_depend d join pg_extension e on e.oid=d.refobjid
where d.refclassid='pg_extension'::regclass and d.deptype='e'
order by e.extname,d.classid::regclass::text,d.objid,d.objsubid
limit 40 offset 0; -- repeat offsets 40 and 80
```

## Captured object names

### pg_cron
- pg_class: sequence cron.jobid_seq; table cron.job; sequence cron.runid_seq; table cron.job_run_details
- pg_namespace: schema cron
- pg_proc: cron.schedule(text,text); cron.unschedule(bigint); cron.job_cache_invalidate(); cron.schedule(text,text,text); cron.alter_job(bigint,text,text,text,text,boolean); cron.schedule_in_database(text,text,text,text,text,boolean); cron.unschedule(text)
- pg_type: cron.job[]; cron.job; cron.job_run_details[]; cron.job_run_details

### pg_net
- pg_class: sequence net.http_request_queue_id_seq; table net.http_request_queue; table net._http_response
- pg_namespace: schema net
- pg_proc: net.check_worker_is_up(); net._await_response(bigint); net._urlencode_string(character varying); net._encode_url_with_params_array(text,text[]); net.worker_restart(); net.wait_until_running(); net.wake(); net.http_get(text,jsonb,jsonb,integer); net.http_post(text,jsonb,jsonb,jsonb,integer); net.http_delete(text,jsonb,jsonb,integer,jsonb); net._http_collect_response(bigint,boolean); net.http_collect_response(bigint,boolean)
- pg_type: net.http_method[]; net.http_method; net.http_request_queue[]; net.http_request_queue; net._http_response[]; net._http_response; net.request_status[]; net.request_status; net.http_response[]; net.http_response; net.http_response_result[]; net.http_response_result

### pg_stat_statements
- pg_class: view pg_stat_statements_info; view pg_stat_statements
- pg_proc: pg_stat_statements_info(); pg_stat_statements(boolean); pg_stat_statements_reset(oid,oid,bigint,boolean)
- pg_type: pg_stat_statements_info[]; pg_stat_statements_info; pg_stat_statements[]; pg_stat_statements

### pgcrypto
- pg_proc: digest(text,text); digest(bytea,text); hmac(text,text,text); hmac(bytea,bytea,text); crypt(text,text); gen_salt(text); gen_salt(text,integer); encrypt(bytea,bytea,text); decrypt(bytea,bytea,text); encrypt_iv(bytea,bytea,bytea,text); decrypt_iv(bytea,bytea,bytea,text); gen_random_bytes(integer); extensions.gen_random_uuid(); pgp_sym_encrypt(text,text); pgp_sym_encrypt_bytea(bytea,text); pgp_sym_encrypt(text,text,text); pgp_sym_encrypt_bytea(bytea,text,text); pgp_sym_decrypt(bytea,text); pgp_sym_decrypt_bytea(bytea,text); pgp_sym_decrypt(bytea,text,text); pgp_sym_decrypt_bytea(bytea,text,text); pgp_pub_encrypt(text,bytea); pgp_pub_encrypt_bytea(bytea,bytea); pgp_pub_encrypt(text,bytea,text); pgp_pub_encrypt_bytea(bytea,bytea,text); pgp_pub_decrypt(bytea,bytea); pgp_pub_decrypt_bytea(bytea,bytea); pgp_pub_decrypt(bytea,bytea,text); pgp_pub_decrypt_bytea(bytea,bytea,text); pgp_pub_decrypt(bytea,bytea,text,text); pgp_pub_decrypt_bytea(bytea,bytea,text,text); pgp_key_id(bytea); armor(bytea); armor(bytea,text[],text[]); dearmor(text); pgp_armor_headers(text)

### plpgsql
- pg_language: language plpgsql
- pg_proc: plpgsql_call_handler(); plpgsql_inline_handler(internal); plpgsql_validator(oid)

### supabase_vault
- pg_class: table vault.secrets; view vault.decrypted_secrets
- pg_proc: vault._crypto_aead_det_encrypt(bytea,bytea,bigint,bytea,bytea); vault._crypto_aead_det_decrypt(bytea,bytea,bigint,bytea,bytea); vault._crypto_aead_det_noncegen(); vault.create_secret(text,text,text,uuid); vault.update_secret(uuid,text,text,text,uuid)
- pg_type: vault.secrets[]; vault.secrets; vault.decrypted_secrets[]; vault.decrypted_secrets

### uuid-ossp
- pg_proc: uuid_nil(); uuid_ns_dns(); uuid_ns_url(); uuid_ns_oid(); uuid_ns_x500(); uuid_generate_v1(); uuid_generate_v1mc(); uuid_generate_v3(uuid,text); uuid_generate_v4(); uuid_generate_v5(uuid,text)

## Count and integrity notes
- Independent count query returned 114 extension-owned dependency rows.
- The 3 paginated queries were bounded at 40 rows each; offset 80 returned the final page.
- This is the direct extension membership inventory via `pg_depend.deptype='e'`, not a marketplace dependency closure.
- Some names in this transcription are from connector results; compare against a raw machine-readable catalogue export and final pg_dump before using as canonical.
- Extension versions/schema/owner inventory is in the separate extension summary artifact.

No production writes, grants/revokes, migrations, or candidate SQL execution. Release NO-GO; PR #1 remains a draft.
