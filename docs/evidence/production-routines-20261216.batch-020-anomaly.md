# Production routine page — batch 020 (source completeness exception)

- Captured: 2026-12-16
- Project: owvvimydkjsjlrmnzvdi
- Query: public/private routines ordered by schema, routine name and identity arguments; LIMIT 5 OFFSET 95.
- The connector returned six rows despite LIMIT 5. This page is therefore recorded as anomalous and is NOT counted toward the persisted full-definition inventory.
- The complete raw output was retrieved in the tool session, but this evidence note preserves only metadata; recapture with a deterministic keyset page before claiming full source persistence.

| Routine | Identity arguments | Owner | Language | Kind | Security definer | Volatility | Raw ACL |
|---|---|---|---|---|---|---|---|
| public.media_remove_fan_photo | _record_id uuid, _reason text | postgres | plpgsql | f | yes | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| public.media_reorder_fan_photos | _ids uuid[], _reason text | postgres | plpgsql | f | yes | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| public.media_save_fan_photo | _record_id uuid, _image_path text, _caption text, _fixture_url text, _photo_date date, _alt_text text, _identifiable_children boolean, _reason text | postgres | plpgsql | f | yes | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| public.media_save_social_post | _record_id uuid, _title text, _copy_text text, _channel text, _planned_for date, _post_url text, _status text, _reason text | postgres | plpgsql | f | yes | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |
| public.media_save_social_stats | _record_id uuid, _reach bigint, _impressions bigint, _likes bigint, _comments bigint, _shares bigint, _saves bigint, _link_clicks bigint, _followers_gained bigint, _posted_at date, _post_url text, _reason text | postgres | plpgsql | f | yes | volatile | {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres} |

## Required recapture
- Re-run with a stable keyset predicate (schema/name/identity arguments) and explicit row count, or page by unique routine OID within the same snapshot.
- Persist each complete pg_get_functiondef body before moving on.
- Verify page cardinality against the independent count.
- Do not infer the missing sixth row's identity from this output or mark the page complete.

## Safety
Read-only catalog extraction only. No production writes, grants, revokes or candidate migrations were executed.
