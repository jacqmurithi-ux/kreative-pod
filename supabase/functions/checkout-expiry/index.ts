import { createClient } from "npm:@supabase/supabase-js@2";
import { sendOperationalAlert, type OperationalAlert } from "../_shared/ops-alerts.ts";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("KP_ALLOWED_ORIGIN") ?? "https://pod.timauunionfc.co.ke",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

function constantTimeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

type AlertRow = {
  id: string; lease_token: string; event: OperationalAlert["event"];
  severity: OperationalAlert["severity"]; environment: string; created_at: string;
  summary: string; attributes: Record<string, string | number | boolean>; attempt_count: number;
};

async function drainAlertOutbox(admin: ReturnType<typeof createClient<any>>, max = 10) {
  let delivered = 0, deferred = 0;
  for (let i = 0; i < max; i++) {
    const { data: row, error } = await admin.rpc("kp_ops_alert_claim", { p_lease_seconds: 30 });
    if (error) throw error;
    if (!row) break;
    const alert = row as AlertRow;
    const acknowledged = await sendOperationalAlert({
      event: alert.event,
      severity: alert.severity,
      environment: alert.environment,
      occurred_at: alert.created_at,
      correlation_id: alert.id,
      summary: alert.summary,
      attributes: alert.attributes ?? {},
    });
    const result = acknowledged
      ? await admin.rpc("kp_ops_alert_complete", { p_alert_id: alert.id, p_lease_token: alert.lease_token })
      : await admin.rpc("kp_ops_alert_retry", {
          p_alert_id: alert.id, p_lease_token: alert.lease_token, p_error_code: "receiver_unavailable",
        });
    if (result.error || result.data !== true) throw result.error ?? new Error("Alert outbox lease was lost");
    if (acknowledged) delivered++; else deferred++;
  }
  return { delivered, deferred };
}

export async function handleExpiryRequest(req: Request) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const body = await req.json().catch(() => ({}));
  const watchdog = body?.mode === "watchdog";
  const secret = Deno.env.get(watchdog ? "KP_EXPIRY_WATCHDOG_SECRET" : "KP_EXPIRY_JOB_SECRET") ?? "";
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\\s+/i, "");
  if (!secret || !constantTimeEqual(token, secret)) return json({ error: "Unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY");
  if (!url || !serviceKey) return json({ error: "Expiry worker is not configured" }, 503);

  const limit = body?.limit === undefined ? 100 : Number(body.limit);
  if (!Number.isInteger(limit) || limit < 1 || limit > 1000) return json({ error: "limit must be an integer from 1 to 1000" }, 400);
  const environment = (Deno.env.get("KP_ENVIRONMENT") ?? "UNLABELLED").slice(0, 40);
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  if (watchdog) {
    const { data: health, error } = await admin.rpc("kp_expiry_check_health", {
      p_batch_limit: limit, p_environment: environment,
    });
    if (error) return json({ error: "Expiry health check failed" }, 500);
    try {
      const alerts = await drainAlertOutbox(admin);
      return json({ mode: "watchdog", health, alerts });
    } catch {
      return json({ error: "Alert outbox processing failed" }, 503);
    }
  }

  const requestedSlot = body?.scheduled_for === undefined ? new Date() : new Date(body.scheduled_for);
  if (Number.isNaN(requestedSlot.getTime())) return json({ error: "scheduled_for must be a valid timestamp" }, 400);
  const slot = new Date(Math.floor(requestedSlot.getTime() / 60_000) * 60_000).toISOString();
  const { data: lease, error: leaseError } = await admin.rpc("kp_expiry_scheduler_begin", {
    p_schedule_slot: slot, p_lease_seconds: 120,
  });
  if (leaseError || !lease) return json({ error: "Could not acquire expiry scheduler lease" }, 503);
  if (!lease.acquired) {
    return json({ skipped: true, reason: lease.reason, run_id: lease.run_id, retry_at: lease.retry_at ?? null });
  }

  const runId = lease.run_id as string;
  const leaseToken = lease.lease_token as string;
  const { data, error } = await admin.rpc("kp_expire_unpaid_checkouts", { p_limit: limit });
  if (error) {
    const correlationId = crypto.randomUUID();
    const errorCode = /^[A-Z0-9_]{1,20}$/.test(error.code ?? "") ? error.code! : "worker_failed";
    await admin.rpc("kp_enqueue_ops_alert", {
      p_dedupe_key: `expiry_invocation_failed:${runId}`,
      p_event: "expiry_invocation_failed",
      p_severity: "critical",
      p_environment: environment,
      p_summary: "Unpaid checkout expiry worker failed; scheduler retry is required.",
      p_attributes: { error_code: errorCode, run_id: runId, correlation_id: correlationId },
    });
    await admin.rpc("kp_expiry_scheduler_finish", {
      p_run_id: runId, p_lease_token: leaseToken, p_success: false, p_error_code: errorCode,
    });
    try {
      const alerts = await drainAlertOutbox(admin);
      return json({ error: "Expiry worker failed", run_id: runId, alert_delivery: alerts }, 500);
    } catch {
      return json({ error: "Expiry worker failed; alert remains queued for retry", run_id: runId }, 500);
    }
  }

  const { data: health, error: healthError } = await admin.rpc("kp_expiry_check_health", {
    p_batch_limit: limit, p_environment: environment,
  });
  if (healthError) {
    await admin.rpc("kp_expiry_scheduler_finish", {
      p_run_id: runId, p_lease_token: leaseToken, p_success: false, p_expired_count: Number(data), p_error_code: "health_check_failed",
    });
    return json({ error: "Expiry health check failed", run_id: runId }, 500);
  }
  const backlog = Number(health?.backlog_count ?? 0);
  const finished = await admin.rpc("kp_expiry_scheduler_finish", {
    p_run_id: runId, p_lease_token: leaseToken, p_success: true,
    p_expired_count: Number(data), p_backlog_count: backlog,
  });
  if (finished.error || finished.data !== true) return json({ error: "Could not persist expiry run completion", run_id: runId }, 500);

  try {
    const alerts = await drainAlertOutbox(admin);
    return json({ run_id: runId, schedule_slot: slot, expired_count: data, backlog_count: backlog, alerts });
  } catch {
    return json({ run_id: runId, schedule_slot: slot, expired_count: data, backlog_count: backlog,
      warning: "Expiry completed; alert outbox remains queued for retry" });
  }
}

if (import.meta.main) Deno.serve(handleExpiryRequest);
