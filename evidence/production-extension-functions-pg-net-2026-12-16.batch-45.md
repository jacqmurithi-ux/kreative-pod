# Extension-owned function definitions — pg_net — batch 45

- Project: Timau Union FC (`owvvimydkjsjlrmnzvdi`)
- PostgreSQL 17.11; extension pg_net 0.20.4.
- Source: `pg_depend` extension ownership edges (`deptype='e'`) joined to `pg_proc`.
- Twelve functions returned. All are owned by `supabase_admin`, `prosecdef=false`, `proconfig=NULL`. All three role checks (anon/authenticated/service_role) returned true for each function.
- `provolatile` is shown per row; definitions are verbatim `pg_get_functiondef` output.

## Query

```sql
SELECT e.extname,e.extversion,d.objid AS object_oid,
       n.nspname AS function_schema,p.proname,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_function_result(p.oid) AS result_type,
       p.provolatile,p.prosecdef,p.proconfig,
       pg_get_userbyid(p.proowner) AS owner_role,
       has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,
       has_function_privilege('service_role',p.oid,'EXECUTE') AS service_role_execute,
       pg_get_functiondef(p.oid) AS function_definition
FROM pg_depend d
JOIN pg_extension e ON d.refclassid='pg_extension'::regclass AND d.refobjid=e.oid
JOIN pg_proc p ON d.classid='pg_proc'::regclass AND d.objid=p.oid
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE d.deptype='e' AND e.extname='pg_net'
ORDER BY n.nspname,p.proname,identity_arguments;
```

## Captured function inventory and definitions

| OID | Function | Result | Volatility | Exact definition |
|---:|---|---|:---:|---|
| 18592 | net._await_response(request_id bigint) | boolean | v | `CREATE OR REPLACE FUNCTION net._await_response(request_id bigint) RETURNS boolean LANGUAGE plpgsql AS $function$ DECLARE rec net._http_response; BEGIN WHILE rec IS NULL LOOP SELECT * INTO rec FROM net._http_response WHERE id = request_id; IF rec IS NULL THEN PERFORM pg_sleep(0.05); END IF; END LOOP; RETURN true; END; $function$` |
| 18594 | net._encode_url_with_params_array(url text, params_array text[]) | text | i | `CREATE OR REPLACE FUNCTION net._encode_url_with_params_array(url text, params_array text[]) RETURNS text LANGUAGE c IMMUTABLE AS '$libdir/pg_net', $function$_encode_url_with_params_array$function$` |
| 18615 | net._http_collect_response(request_id bigint, async boolean) | net.http_response_result | v | `CREATE OR REPLACE FUNCTION net._http_collect_response(request_id bigint, async boolean DEFAULT true) RETURNS net.http_response_result LANGUAGE plpgsql AS $function$ DECLARE rec net._http_response; req_exists boolean; BEGIN IF NOT async THEN PERFORM net._await_response(request_id); END IF; SELECT * INTO rec FROM net._http_response WHERE id = request_id; IF rec IS NULL OR rec.error_msg IS NOT NULL THEN RETURN ('ERROR', coalesce(rec.error_msg, 'request matching request_id not found'), null)::net.http_response_result; END IF; RETURN ('SUCCESS', 'ok', (rec.status_code, rec.headers, rec.content)::net.http_response)::net.http_response_result; END; $function$` |
| 18593 | net._urlencode_string(string character varying) | text | i | `CREATE OR REPLACE FUNCTION net._urlencode_string(string character varying) RETURNS text LANGUAGE c IMMUTABLE AS '$libdir/pg_net', $function$_urlencode_string$function$` |
| 18584 | net.check_worker_is_up() | void | v | `CREATE OR REPLACE FUNCTION net.check_worker_is_up() RETURNS void LANGUAGE plpgsql AS $function$ BEGIN IF NOT EXISTS (SELECT pid FROM pg_stat_activity WHERE backend_type ILIKE '%pg_net%') THEN RAISE EXCEPTION USING message = 'the pg_net background worker is not up', detail = 'the pg_net background worker is down due to an internal error and cannot process requests', hint = 'make sure that you didn''t modify any of pg_net internal tables'; END IF; END $function$` |
| 18616 | net.http_collect_response(request_id bigint, async boolean) | net.http_response_result | v | `CREATE OR REPLACE FUNCTION net.http_collect_response(request_id bigint, async boolean DEFAULT true) RETURNS net.http_response_result LANGUAGE plpgsql AS $function$ BEGIN RAISE NOTICE 'The net.http_collect_response function is deprecated.'; SELECT net._http_collect_response(request_id, async); END; $function$` |
| 18600 | net.http_delete(url text, params jsonb, headers jsonb, timeout_milliseconds integer, body jsonb) | bigint | v | `CREATE OR REPLACE FUNCTION net.http_delete(url text, params jsonb DEFAULT '{}'::jsonb, headers jsonb DEFAULT '{}'::jsonb, timeout_milliseconds integer DEFAULT 5000, body jsonb DEFAULT NULL::jsonb) RETURNS bigint LANGUAGE plpgsql AS $function$ DECLARE request_id bigint; params_array text[]; BEGIN SELECT coalesce(array_agg(net._urlencode_string(key) || '=' || net._urlencode_string(value)), '{}') INTO params_array FROM jsonb_each_text(params); INSERT INTO net.http_request_queue(method, url, headers, body, timeout_milliseconds) VALUES ('DELETE', net._encode_url_with_params_array(url, params_array), headers, convert_to(body::text, 'UTF8'), timeout_milliseconds) RETURNING id INTO request_id; PERFORM net.wake(); RETURN request_id; END $function$` |
| 18598 | net.http_get(url text, params jsonb, headers jsonb, timeout_milliseconds integer) | bigint | v | `CREATE OR REPLACE FUNCTION net.http_get(url text, params jsonb DEFAULT '{}'::jsonb, headers jsonb DEFAULT '{}'::jsonb, timeout_milliseconds integer DEFAULT 5000) RETURNS bigint LANGUAGE plpgsql AS $function$ DECLARE request_id bigint; params_array text[]; BEGIN SELECT coalesce(array_agg(net._urlencode_string(key) || '=' || net._urlencode_string(value)), '{}') INTO params_array FROM jsonb_each_text(params); INSERT INTO net.http_request_queue(method, url, headers, timeout_milliseconds) VALUES ('GET', net._encode_url_with_params_array(url, params_array), headers, timeout_milliseconds) RETURNING id INTO request_id; PERFORM net.wake(); RETURN request_id; END $function$` |
| 18599 | net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer) | bigint | v | `CREATE OR REPLACE FUNCTION net.http_post(url text, body jsonb DEFAULT '{}'::jsonb, params jsonb DEFAULT '{}'::jsonb, headers jsonb DEFAULT '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds integer DEFAULT 5000) RETURNS bigint LANGUAGE plpgsql AS $function$ DECLARE request_id bigint; params_array text[]; content_type text; BEGIN SELECT header_value INTO content_type FROM jsonb_each_text(coalesce(headers, '{}'::jsonb)) r(header_name, header_value) WHERE lower(header_name) = 'content-type' LIMIT 1; IF content_type IS NULL THEN SELECT headers || '{"Content-Type": "application/json"}'::jsonb INTO headers; END IF; IF content_type <> 'application/json' THEN RAISE EXCEPTION 'Content-Type header must be "application/json"'; END IF; SELECT coalesce(array_agg(net._urlencode_string(key) || '=' || net._urlencode_string(value)), '{}') INTO params_array FROM jsonb_each_text(params); INSERT INTO net.http_request_queue(method, url, headers, body, timeout_milliseconds) VALUES ('POST', net._encode_url_with_params_array(url, params_array), headers, convert_to(body::text, 'UTF8'), timeout_milliseconds) RETURNING id INTO request_id; PERFORM net.wake(); RETURN request_id; END $function$` |
| 18596 | net.wait_until_running() | void | v | `CREATE OR REPLACE FUNCTION net.wait_until_running() RETURNS void LANGUAGE c AS '$libdir/pg_net', $function$wait_until_running$function$` |
| 18597 | net.wake() | void | v | `CREATE OR REPLACE FUNCTION net.wake() RETURNS void LANGUAGE c AS '$libdir/pg_net', $function$wake$function$` |
| 18595 | net.worker_restart() | boolean | v | `CREATE OR REPLACE FUNCTION net.worker_restart() RETURNS boolean LANGUAGE c AS '$libdir/pg_net', $function$worker_restart$function$` |

## Capture limitation

The definitions above are compacted onto single lines for this evidence table; the SQL tool's original multi-line formatting is not byte-for-byte preserved. For a canonical reconstructable export, obtain the exact schema dump from an authorized PostgreSQL client. This batch is object-level evidence, not a replacement for `pg_dump`.

No production writes, candidate SQL changes, admin provisioning, merges or deployments.
