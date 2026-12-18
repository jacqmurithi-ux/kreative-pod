import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("KP_ALLOWED_ORIGIN") ?? "https://pod.timauunionfc.co.ke",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

export async function handleReconciliationRequest(req: Request) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "GET" && req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "Administrator session required" }, 401);
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY");
  if (!url || !anonKey) return json({ error: "Reconciliation service is not configured" }, 503);

  const client = createClient(url, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await client.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "Invalid or expired administrator session" }, 401);

  if (req.method === "GET") {
    const status = new URL(req.url).searchParams.get("status");
    const { data, error } = await client.rpc("kp_list_payment_reconciliations", { p_status: status || null });
    if (error) {
      const denied = error.code === "42501" || /administrator access required/i.test(error.message);
      return json({ error: denied ? "Marketplace administrator access required" : "Could not load reconciliation cases" }, denied ? 403 : 500);
    }
    return json(data);
  }

  const body = await req.json().catch(() => null);
  if (!body || typeof body.case_id !== "string" || typeof body.action !== "string" || typeof body.note !== "string") {
    return json({ error: "Provide case_id, action and note" }, 400);
  }
  const allowed = ["review", "authorize_refund", "confirm_refund", "authorize_fulfilment"];
  if (!allowed.includes(body.action)) return json({ error: "Unsupported reconciliation action" }, 400);
  const { data, error } = await client.rpc("kp_reconcile_payment_case", {
    p_case_id: body.case_id,
    p_action: body.action,
    p_note: body.note,
    p_provider_refund_reference: body.provider_refund_reference ?? null,
  });
  if (error) {
    const fulfilmentBlocked = body.action === "authorize_fulfilment" &&
      /insufficient available stock|inventory row missing|inventory changed during fulfilment/i.test(error.message);
    if (fulfilmentBlocked) {
      const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY");
      if (!serviceKey) return json({ error: "Fulfilment was blocked and its operational alert could not be persisted" }, 503);
      const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
      const { error: alertError } = await admin.rpc("kp_enqueue_ops_alert", {
        p_dedupe_key: `fulfilment_blocked:${body.case_id}`,
        p_event: "fulfilment_blocked",
        p_severity: "high",
        p_environment: (Deno.env.get("KP_ENVIRONMENT") ?? "UNLABELLED").slice(0, 40),
        p_summary: "Late-payment fulfilment recovery was blocked by unavailable or changed inventory.",
        p_attributes: { reconciliation_id: body.case_id, reason: "inventory_unavailable" },
      });
      if (alertError) {
        console.error("Could not persist fulfilment-blocked alert", alertError.message);
        return json({ error: "Fulfilment was blocked; operational alert persistence failed" }, 503);
      }
    }
    const denied = error.code === "42501" || /role required|administrator|different administrator/i.test(error.message);
    return json({ error: error.message }, denied ? 403 : 409);
  }
  return json(data);
}

if (import.meta.main) Deno.serve(handleReconciliationRequest);
