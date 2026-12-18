-- Durable scheduler and alert outbox assertions; run only against disposable local Supabase.
do $$
declare
  v_slot timestamptz := date_trunc('minute',now()) - interval '2 minutes';
  v_second_slot timestamptz := date_trunc('minute',now()) - interval '3 minutes';
  v_first jsonb;
  v_duplicate jsonb;
  v_finished boolean;
  v_retry jsonb;
  v_alert_id uuid;
  v_alert_duplicate uuid;
  v_claim jsonb;
  v_retried boolean;
  v_status text;
  v_attempts integer;
  v_health jsonb;
begin
  if to_regclass('public.kp_expiry_scheduler_config') is null
    or to_regclass('public.kp_expiry_scheduler_runs') is null
    or to_regclass('public.kp_ops_alert_outbox') is null then
    raise exception 'Durable scheduler/outbox tables are missing';
  end if;

  v_first := public.kp_expiry_scheduler_begin(v_slot,120);
  if coalesce((v_first->>'acquired')::boolean,false) is not true then
    raise exception 'Expected first scheduler lease to be acquired: %',v_first;
  end if;
  v_duplicate := public.kp_expiry_scheduler_begin(v_slot,120);
  if coalesce((v_duplicate->>'acquired')::boolean,true) is not false
    or v_duplicate->>'reason' <> 'lease_active' then
    raise exception 'Concurrent scheduler invocation was not blocked: %',v_duplicate;
  end if;
  v_finished := public.kp_expiry_scheduler_finish(
    (v_first->>'run_id')::uuid,(v_first->>'lease_token')::uuid,true,0,0,null
  );
  if not v_finished then raise exception 'Could not persist successful scheduler run'; end if;
  v_duplicate := public.kp_expiry_scheduler_begin(v_slot,120);
  if coalesce((v_duplicate->>'acquired')::boolean,true) is not false
    or v_duplicate->>'reason' <> 'already_succeeded' then
    raise exception 'Successful schedule slot was processed twice: %',v_duplicate;
  end if;

  v_first := public.kp_expiry_scheduler_begin(v_second_slot,120);
  if coalesce((v_first->>'acquired')::boolean,false) is not true then
    raise exception 'Expected failure-retry fixture lease: %',v_first;
  end if;
  v_finished := public.kp_expiry_scheduler_finish(
    (v_first->>'run_id')::uuid,(v_first->>'lease_token')::uuid,false,null,null,'XX000'
  );
  if not v_finished then raise exception 'Could not persist failed scheduler run'; end if;
  v_retry := public.kp_expiry_scheduler_begin(v_second_slot,120);
  if coalesce((v_retry->>'acquired')::boolean,true) is not false
    or v_retry->>'reason' <> 'retry_backoff' then
    raise exception 'Failed run did not enforce retry backoff: %',v_retry;
  end if;

  v_alert_id := public.kp_enqueue_ops_alert(
    'ci-outbox-dedupe-001','expiry_invocation_failed','critical','LOCAL-CI',
    'Synthetic scheduler failure for outbox test.',jsonb_build_object('error_code','XX000')
  );
  v_alert_duplicate := public.kp_enqueue_ops_alert(
    'ci-outbox-dedupe-001','expiry_invocation_failed','critical','LOCAL-CI',
    'Duplicate must not create another incident.',jsonb_build_object('error_code','XX000')
  );
  if v_alert_id is distinct from v_alert_duplicate then
    raise exception 'Alert dedupe key created duplicate outbox records';
  end if;
  v_claim := public.kp_ops_alert_claim(30);
  if (v_claim->>'id')::uuid is distinct from v_alert_id
    or v_claim->>'status' <> 'leased' then
    raise exception 'Outbox claim failed: %',v_claim;
  end if;
  v_retried := public.kp_ops_alert_retry(v_alert_id,(v_claim->>'lease_token')::uuid,'receiver_unavailable');
  if not v_retried then raise exception 'Outbox retry transition failed'; end if;
  select status,attempt_count into v_status,v_attempts
    from public.kp_ops_alert_outbox where id=v_alert_id;
  if v_status <> 'pending' or v_attempts <> 1 then
    raise exception 'Outbox retry state mismatch: %, %',v_status,v_attempts;
  end if;
  if public.kp_ops_alert_claim(30) is not null then
    raise exception 'Outbox ignored its retry backoff';
  end if;

  v_alert_id := public.kp_enqueue_ops_alert(
    'ci-outbox-complete-001','expiry_backlog_growing','high','LOCAL-CI',
    'Synthetic backlog test.',jsonb_build_object('backlog_count',12)
  );
  v_claim := public.kp_ops_alert_claim(30);
  if (v_claim->>'id')::uuid is distinct from v_alert_id then
    raise exception 'Second alert was not claimable';
  end if;
  if not public.kp_ops_alert_complete(v_alert_id,(v_claim->>'lease_token')::uuid) then
    raise exception 'Outbox acknowledgement failed';
  end if;
  select status into v_status from public.kp_ops_alert_outbox where id=v_alert_id;
  if v_status <> 'delivered' then raise exception 'Alert was not marked delivered'; end if;

  -- Force the local scheduler heartbeat beyond its configured threshold and verify watchdog detection.
  update public.kp_expiry_scheduler_config
    set activated_at=now()-interval '5 minutes',expected_interval_seconds=60
    where singleton=true;
  update public.kp_expiry_scheduler_runs
    set started_at=now()-interval '5 minutes',finished_at=now()-interval '5 minutes'
    where schedule_slot in (v_slot,v_second_slot);
  v_health := public.kp_expiry_check_health(100,'LOCAL-CI');
  if v_health->>'last_scheduler_activity_at' is null
    or not exists (
      select 1 from public.kp_ops_alert_outbox
      where dedupe_key like 'expiry_scheduler_overdue:%'
        and event='expiry_scheduler_overdue'
        and environment='LOCAL-CI'
    ) then
    raise exception 'Watchdog did not persist an overdue-scheduler alert: %',v_health;
  end if;
end $$;
