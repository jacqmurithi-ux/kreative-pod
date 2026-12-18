import { createClient } from "npm:@supabase/supabase-js@2";
import { sendOperationalAlert } from "../_shared/ops-alerts.ts";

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

export async function handleExpiryRequest(req: Request) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const secret = Deno.env.get("KP_EXPIRY_JOB_SECRET") ?? "";
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!secret || !constantTimeEqual(token, secret)) return json({ error: "Unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY");
  if (!url || !serviceKey) return json({ error: "Expiry worker is not configured" }, 503);

  const body = await req.json().catch(() => ({}));
  const limit = body?.limit === undefined ? 100 : Number(body.limit);
  if (!Number.isInteger(limit) || limit < 1 || limit > 1000) return json({ error: "limit must be an integer from 1 to 1000" }, 400);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await admin.rpc("kp_expire_unpaid_checkouts", { p_limit: limit });
  if (error) {
    const correlationId = crypto.randomUUID();
    console.error("checkout expiry worker failed", { correlation_id: correlationId, error_code: error.code ?? "unknown" });
    const alertDelivered = await sendOperationalAlert({
      event: "expiry_invocation_failed",
      severity: "critical",
      environment: Deno.env.get("KP_ENVIRONMENT") ?? "UNLABELLED",
      occurred_at: new Date().toISOString(),
      correlation_id: correlationId,
      summary: "Unpaid checkout expiry worker failed; scheduler retry is required.",
      attributes: { error_code: /^[A-Z0-9_]{1,20}$/.test(error.code ?? "") ? error.code! : "unknown" },
    });
    if (!alertDelivered) {
      // Do not recursively emit another webhook alert when the receiver is unavailable.
      // Preserve a redacted, searchable signal for the scheduler/platform log collector.
      console.error("checkout expiry failure alert was not delivered", {
        correlation_id: correlationId,
        alert_event: "expiry_invocation_failed",
      });
    }
    return json({
      error: "Expiry worker failed",
      correlation_id: correlationId,
      alert_delivery: alertDelivered ? "acknowledged" : "not_acknowledged",
    }, 500);
  }
  return json({ expired_count: data, batch_limit: limit });
}

if (import.meta.main) Deno.serve(handleExpiryRequest);
