-- KREATIVE POD 2.0 — durable expiry scheduling and operational alert outbox
-- Isolated-development migration only. No hosted scheduler is configured here.
begin;

create table public.kp_expiry_scheduler_config (
  singleton boolean primary key default true check (singleton),
  activated_at timestamptz not null default now(),
  expected_interval_seconds integer not null default 60 check (expected_interval_seconds between 30 and 3600),
  updated_at timestamptz not null default now()
);
insert into public.kp_expiry_scheduler_config(singleton) values (true) on conflict(singleton) do nothing;
alter table public.kp_expiry_scheduler_config enable row level security;
revoke all on public.kp_expiry_scheduler_config from public, anon, authenticated;
grant select on public.kp_expiry_scheduler_config to service_role;

create table public.kp_expiry_scheduler_runs (
  id uuid primary key default gen_random_uuid(),
  schedule_slot timestamptz not null,
  attempt_no integer not null check (attempt_no > 0),
  status text not null check (status in ('running','succeeded','failed','abandoned')),
  lease_token uuid not null,
  lease_until timestamptz not null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  next_retry_at timestamptz,
  expired_count integer,
  backlog_count integer,
  error_code text,
  created_at timestamptz not null default now(),
  unique(schedule_slot, attempt_no)
);
create index kp_expiry_scheduler_runs_recent_idx
  on public.kp_expiry_scheduler_runs(schedule_slot desc, attempt_no desc);
create unique index kp_expiry_scheduler_runs_one_success_idx
  on public.kp_expiry_scheduler_runs(schedule_slot) where status='succeeded';
alter table public.kp_expiry_scheduler_runs enable row level security;
revoke all on public.kp_expiry_scheduler_runs from public, anon, authenticated;
grant select, insert, update on public.kp_expiry_scheduler_runs to service_role;

create table public.kp_ops_alert_outbox (
  id uuid primary key default gen_random_uuid(),
  dedupe_key text not null unique,
  event text not null check (event in (
    'expiry_invocation_failed','expiry_scheduler_overdue','expiry_backlog_growing',
    'late_payment_unresolved','refund_awaiting_confirmation','fulfilment_blocked',
    'alert_delivery_failed'
  )),
  severity text not null check (severity in ('critical','high')),
  environment text not null,
  summary text not null check (length(summary) between 1 and 200),
  attributes jsonb not null default '{}'::jsonb check (jsonb_typeof(attributes)='object'),
  status text not null default 'pending' check (status in ('pending','leased','delivered','dead')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  next_attempt_at timestamptz not null default now(),
  lease_token uuid,
  lease_until timestamptz,
  delivered_at timestamptz,
  last_error_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index kp_ops_alert_outbox_ready_idx
  on public.kp_ops_alert_outbox(status,next_attempt_at,created_at)
  where status in ('pending','leased');
alter table public.kp_ops_alert_outbox enable row level security;
revoke all on public.kp_ops_alert_outbox from public, anon, authenticated;
grant select, insert, update on public.kp_ops_alert_outbox to service_role;

create or replace function public.kp_expiry_scheduler_begin(
  p_schedule_slot timestamptz,
  p_lease_seconds integer default 120
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_latest public.kp_expiry_scheduler_runs%rowtype;
  v_run public.kp_expiry_scheduler_runs%rowtype;
  v_attempt integer;
  v_token uuid := gen_random_uuid();
begin
  if p_schedule_slot is null or p_schedule_slot > now() + interval '30 seconds'
     or p_schedule_slot < now() - interval '1 day'
     or p_lease_seconds not between 15 and 900 then
    raise exception 'Invalid scheduler slot or lease';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_schedule_slot::text, 0));
  select * into v_latest from public.kp_expiry_scheduler_runs
    where schedule_slot=p_schedule_slot order by attempt_no desc limit 1 for update;
  if found then
    if v_latest.status='succeeded' then
      return jsonb_build_object('acquired',false,'reason','already_succeeded','run_id',v_latest.id);
    end if;
    if v_latest.status='running' and v_latest.lease_until > now() then
      return jsonb_build_object('acquired',false,'reason','lease_active','run_id',v_latest.id);
    end if;
    if v_latest.status='failed' and v_latest.next_retry_at > now() then
      return jsonb_build_object('acquired',false,'reason','retry_backoff','run_id',v_latest.id,
        'retry_at',v_latest.next_retry_at);
    end if;
    v_attempt := v_latest.attempt_no + 1;
    if v_latest.status='running' then
      update public.kp_expiry_scheduler_runs set status='abandoned',finished_at=now(),
        error_code='lease_expired' where id=v_latest.id;
    end if;
  else
    v_attempt := 1;
  end if;
  insert into public.kp_expiry_scheduler_runs(schedule_slot,attempt_no,status,lease_token,lease_until)
  values(p_schedule_slot,v_attempt,'running',v_token,now()+make_interval(secs=>p_lease_seconds))
  returning * into v_run;
  return jsonb_build_object('acquired',true,'run_id',v_run.id,'lease_token',v_run.lease_token,
    'attempt_no',v_run.attempt_no);
end;
$$;

create or replace function public.kp_expiry_scheduler_finish(
  p_run_id uuid,
  p_lease_token uuid,
  p_success boolean,
  p_expired_count integer default null,
  p_backlog_count integer default null,
  p_error_code text default null
) returns boolean
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_run public.kp_expiry_scheduler_runs%rowtype;
begin
  if p_expired_count is not null and p_expired_count < 0 then raise exception 'Invalid expired count'; end if;
  if p_backlog_count is not null and p_backlog_count < 0 then raise exception 'Invalid backlog count'; end if;
  select * into v_run from public.kp_expiry_scheduler_runs
    where id=p_run_id and lease_token=p_lease_token and status='running' for update;
  if not found then return false; end if;
  update public.kp_expiry_scheduler_runs set
    status=case when p_success then 'succeeded' else 'failed' end,
    finished_at=now(),
    next_retry_at=case when p_success then null else
      now() + least(interval '1 minute' * power(2::numeric, least(v_run.attempt_no-1,4)), interval '15 minutes') end,
    expired_count=p_expired_count,
    backlog_count=p_backlog_count,
    error_code=case when p_success then null else left(coalesce(p_error_code,'worker_failed'),40) end
    where id=p_run_id;
  return true;
end;
$$;

create or replace function public.kp_enqueue_ops_alert(
  p_dedupe_key text,p_event text,p_severity text,p_environment text,p_summary text,p_attributes jsonb default '{}'::jsonb
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_id uuid;
begin
  if p_dedupe_key is null or length(p_dedupe_key) not between 1 and 180
    or p_event not in ('expiry_invocation_failed','expiry_scheduler_overdue','expiry_backlog_growing',
      'late_payment_unresolved','refund_awaiting_confirmation','fulfilment_blocked','alert_delivery_failed')
    or p_severity not in ('critical','high') then raise exception 'Invalid operational alert'; end if;
  insert into public.kp_ops_alert_outbox(dedupe_key,event,severity,environment,summary,attributes)
  values(p_dedupe_key,p_event,p_severity,left(coalesce(p_environment,'UNLABELLED'),40),
    left(p_summary,200),coalesce(p_attributes,'{}'::jsonb))
  on conflict(dedupe_key) do nothing returning id into v_id;
  if v_id is null then select id into v_id from public.kp_ops_alert_outbox where dedupe_key=p_dedupe_key; end if;
  return v_id;
end;
$$;

create or replace function public.kp_expiry_check_health(p_batch_limit integer default 100,p_environment text default 'UNLABELLED')
returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_last_success timestamptz;
  v_last_activity timestamptz;
  v_latest_started timestamptz;
  v_activated_at timestamptz;
  v_expected_interval integer;
  v_dead_alerts integer;
  v_backlog integer;
  v_oldest timestamptz;
  v_now timestamptz := now();
  v_hour text := to_char(date_trunc('hour',v_now) at time zone 'UTC','YYYYMMDDHH24');
begin
  if p_batch_limit not between 1 and 1000 then raise exception 'Invalid batch limit'; end if;
  select max(finished_at) into v_last_success from public.kp_expiry_scheduler_runs where status='succeeded';
  select activated_at,expected_interval_seconds into v_activated_at,v_expected_interval
    from public.kp_expiry_scheduler_config where singleton=true;
  select max(started_at) into v_latest_started from public.kp_expiry_scheduler_runs;
  select greatest(v_last_success,v_latest_started,v_activated_at) into v_last_activity;
  select count(*)::integer into v_dead_alerts from public.kp_ops_alert_outbox where status='dead' and created_at > v_now-interval '1 day';
  select count(*)::integer,min(expires_at) into v_backlog,v_oldest
    from public.kp_payment_attempts where status in ('initiated','pending') and expires_at <= v_now;
  if v_last_activity is not null and v_last_activity < v_now-make_interval(secs=>v_expected_interval*3) then
    perform public.kp_enqueue_ops_alert('expiry_scheduler_overdue:'||v_hour,
      'expiry_scheduler_overdue','high',left(coalesce(p_environment,'UNLABELLED'),40),
      'Expiry scheduler has missed its expected successful-run window.',
      jsonb_build_object('minutes_since_success',floor(extract(epoch from (v_now-v_last_activity))/60)));
  end if;
  if v_dead_alerts > 0 then
    perform public.kp_enqueue_ops_alert('alert_delivery_failed:'||v_hour,
      'alert_delivery_failed','critical',left(coalesce(p_environment,'UNLABELLED'),40),
      'One or more operational alerts exhausted delivery retries and entered the dead-letter state.',
      jsonb_build_object('dead_alert_count',v_dead_alerts));
  end if;
  if v_backlog > 0 and (v_backlog >= p_batch_limit or v_oldest < v_now-interval '3 minutes') then
    perform public.kp_enqueue_ops_alert('expiry_backlog_growing:'||v_hour,
      'expiry_backlog_growing','high',left(coalesce(p_environment,'UNLABELLED'),40),
      'Expired unpaid checkouts are accumulating beyond the expected processing window.',
      jsonb_build_object('backlog_count',v_backlog,'oldest_age_minutes',floor(extract(epoch from (v_now-v_oldest))/60)));
  end if;
  return jsonb_build_object('last_success_at',v_last_success,'last_scheduler_activity_at',v_last_activity,
    'dead_alert_count',v_dead_alerts,'backlog_count',v_backlog,'oldest_expired_at',v_oldest);
end;
$$;

create or replace function public.kp_ops_alert_claim(p_lease_seconds integer default 30)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_alert public.kp_ops_alert_outbox%rowtype; v_token uuid := gen_random_uuid();
begin
  if p_lease_seconds not between 5 and 300 then raise exception 'Invalid alert lease'; end if;
  select * into v_alert from public.kp_ops_alert_outbox
    where (status='pending' and next_attempt_at<=now())
       or (status='leased' and lease_until<=now())
    order by next_attempt_at,created_at
    limit 1 for update skip locked;
  if not found then return null; end if;
  update public.kp_ops_alert_outbox set status='leased',lease_token=v_token,
    lease_until=now()+make_interval(secs=>p_lease_seconds),attempt_count=attempt_count+1,updated_at=now()
    where id=v_alert.id returning * into v_alert;
  return to_jsonb(v_alert);
end;
$$;

create or replace function public.kp_ops_alert_complete(p_alert_id uuid,p_lease_token uuid)
returns boolean
language plpgsql security definer
set search_path = pg_catalog, public
as $$
begin
  update public.kp_ops_alert_outbox set status='delivered',delivered_at=now(),
    lease_token=null,lease_until=null,updated_at=now()
  where id=p_alert_id and lease_token=p_lease_token and status='leased';
  return found;
end;
$$;

create or replace function public.kp_ops_alert_retry(p_alert_id uuid,p_lease_token uuid,p_error_code text default 'receiver_unavailable')
returns boolean
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare v_attempt integer;
begin
  select attempt_count into v_attempt from public.kp_ops_alert_outbox
    where id=p_alert_id and lease_token=p_lease_token and status='leased' for update;
  if not found then return false; end if;
  update public.kp_ops_alert_outbox set
    status=case when v_attempt>=8 then 'dead' else 'pending' end,
    next_attempt_at=now()+least(interval '1 minute'*power(2::numeric,least(v_attempt-1,5)),interval '30 minutes'),
    last_error_code=left(coalesce(p_error_code,'receiver_unavailable'),40),
    lease_token=null,lease_until=null,updated_at=now()
  where id=p_alert_id;
  return true;
end;
$$;

revoke all on function public.kp_expiry_scheduler_begin(timestamptz,integer) from public,anon,authenticated;
revoke all on function public.kp_expiry_scheduler_finish(uuid,uuid,boolean,integer,integer,text) from public,anon,authenticated;
revoke all on function public.kp_enqueue_ops_alert(text,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.kp_expiry_check_health(integer,text) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_claim(integer) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_complete(uuid,uuid) from public,anon,authenticated;
revoke all on function public.kp_ops_alert_retry(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.kp_expiry_scheduler_begin(timestamptz,integer) to service_role;
grant execute on function public.kp_expiry_scheduler_finish(uuid,uuid,boolean,integer,integer,text) to service_role;
grant execute on function public.kp_enqueue_ops_alert(text,text,text,text,text,jsonb) to service_role;
grant execute on function public.kp_expiry_check_health(integer,text) to service_role;
grant execute on function public.kp_ops_alert_claim(integer) to service_role;
grant execute on function public.kp_ops_alert_complete(uuid,uuid) to service_role;
grant execute on function public.kp_ops_alert_retry(uuid,uuid,text) to service_role;

commit;
