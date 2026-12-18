import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("KP_ALLOWED_ORIGIN") ?? "https://pod.timauunionfc.co.ke",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const url = Deno.env.get("SUPABASE_URL")!;
const secretKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY")!;
const paystackKey = Deno.env.get("PAYSTACK_SECRET_KEY")!;
const paystackWebhookSecret = Deno.env.get("PAYSTACK_WEBHOOK_SECRET") ?? "";
const paystackApiBase = (Deno.env.get("PAYSTACK_API_BASE_URL") ?? "https://api.paystack.co").replace(/\/$/, "");
const admin = createClient(url, secretKey, { auth: { persistSession: false, autoRefreshToken: false } });

function hex(bytes: ArrayBuffer) {
  return [...new Uint8Array(bytes)].map(x => x.toString(16).padStart(2, "0")).join("");
}
async function hmac(secret: string, message: Uint8Array) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const messageBuffer = new ArrayBuffer(message.byteLength);
  new Uint8Array(messageBuffer).set(message);
  return hex(await crypto.subtle.sign("HMAC", key, messageBuffer));
}
function constantTime(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
async function validPaystackSignature(req: Request, raw: Uint8Array) {
  const modern = req.headers.get("paystack-signature");
  if (modern && paystackWebhookSecret) {
    const parts = modern.split(",");
    const timestamp = parts.find(x => x.trim().startsWith("t="))?.trim().slice(2);
    if (!timestamp || Math.abs(Date.now() / 1000 - Number(timestamp)) > 300) return false;
    const signed = new Uint8Array([...new TextEncoder().encode(timestamp + "."), ...raw]);
    const expected = await hmac(paystackWebhookSecret, signed);
    return parts.filter(x => x.trim().startsWith("v1=")).some(x => {
      const signature = x.trim().slice(3).split(":").at(-1) ?? "";
      return constantTime(expected, signature);
    });
  }
  const legacy = req.headers.get("x-paystack-signature");
  if (!legacy || !paystackKey) return false;
  return constantTime(await hmac(paystackKey, raw), legacy);
}
async function initialize(req: Request) {
  const authHeader = req.headers.get("authorization") ?? "";
  let customerUserId: string | null = null;
  if (authHeader.startsWith("Bearer ")) {
    const token = authHeader.slice(7);
    const { data, error } = await admin.auth.getUser(token);
    if (error || !data.user) return json({ error: "Invalid customer session" }, 401);
    customerUserId = data.user.id;
  }
  const body = await req.json().catch(() => null);
  if (!body || !Array.isArray(body.items) || typeof body.email !== "string") return json({ error: "Provide email and cart items" }, 400);
  const items = body.items.map((x: any) => ({ variant_id: String(x.variant_id ?? ""), quantity: Number(x.quantity) }));
  if (items.some((x: any) => !/^[0-9a-f-]{36}$/i.test(x.variant_id) || !Number.isInteger(x.quantity) || x.quantity < 1 || x.quantity > 20)) {
    return json({ error: "Invalid cart item" }, 400);
  }
  if (items.length < 1 || items.length > 20) return json({ error: "Cart must contain 1–20 lines" }, 400);

  const { data: order, error: orderError } = await admin.rpc("kp_create_checkout", {
    p_items: items, p_email: body.email.trim(), p_customer_user_id: customerUserId,
    p_delivery_kes: Number.isInteger(body.delivery_kes) ? body.delivery_kes : 0,
  });
  if (orderError || !order) {
    console.error("checkout validation failed", orderError?.message);
    return json({ error: orderError?.message ?? "Could not create order" }, 409);
  }
  const callbackUrl = Deno.env.get("KP_CHECKOUT_CALLBACK_URL") ?? "https://pod.timauunionfc.co.ke/checkout-return.html";
  let response: Response;
  try {
    response = await fetch(`${paystackApiBase}/transaction/initialize`, {
      method: "POST",
      headers: { Authorization: "Bearer " + paystackKey, "Content-Type": "application/json" },
      body: JSON.stringify({
        email: order.email, amount: order.amount_kes * 100, currency: "KES",
        reference: order.reference, callback_url: callbackUrl,
        metadata: { order_id: order.order_id, order_number: order.order_number, custom_fields: [] },
      }),
      signal: AbortSignal.timeout(15000),
    });
  } catch (error) {
    console.error("Paystack initialize request failed", error);
    const { error: releaseError } = await admin.rpc("kp_cancel_unpaid_checkout", { p_reference: order.reference });
    if (releaseError) console.error("Could not release checkout reservation after Paystack network failure", releaseError.message);
    return json({ error: "Payment provider unavailable. Your reserved stock has been released." }, 502);
  }
  const result = await response.json().catch(() => ({}));
  if (!response.ok || !result.status || !result.data?.authorization_url) {
    console.error("Paystack initialize failed", result.message ?? response.status);
    await admin.rpc("kp_cancel_unpaid_checkout", { p_reference: order.reference });
    return json({ error: "Payment could not be started. Your reserved stock has been released." }, 502);
  }
  const { error: pendingError } = await admin.from("kp_payment_attempts").update({ status: "pending" }).eq("provider_reference", order.reference);
  if (pendingError) {
    console.error("Could not persist pending payment state", pendingError.message);
    await admin.rpc("kp_cancel_unpaid_checkout", { p_reference: order.reference });
    return json({ error: "Payment could not be safely recorded. Reserved stock has been released." }, 503);
  }
  return json({ order_number: order.order_number, reference: order.reference, amount_kes: order.amount_kes, authorization_url: result.data.authorization_url });
}
async function sha256(raw: Uint8Array) {
  const buffer = new ArrayBuffer(raw.byteLength);
  new Uint8Array(buffer).set(raw);
  const digest = await crypto.subtle.digest("SHA-256", buffer);
  return [...new Uint8Array(digest)].map(x => x.toString(16).padStart(2, "0")).join("");
}
async function webhook(req: Request) {
  const raw = new Uint8Array(await req.arrayBuffer());
  if (!(await validPaystackSignature(req, raw))) return json({ error: "Invalid Paystack signature" }, 401);
  let event: any;
  try { event = JSON.parse(new TextDecoder().decode(raw)); } catch { return json({ error: "Invalid JSON" }, 400); }
  if (event.event !== "charge.success" || !event.data?.reference) return json({ received: true });
  const reference = String(event.data.reference);
  let verify: Response;
  try {
    verify = await fetch(`${paystackApiBase}/transaction/verify/${encodeURIComponent(reference)}`, {
      headers: { Authorization: "Bearer " + paystackKey },
      signal: AbortSignal.timeout(15000),
    });
  } catch (error) {
    console.error("Paystack verification request failed", error);
    return json({ error: "Payment verification temporarily unavailable" }, 503);
  }
  const verified = await verify.json().catch(() => ({}));
  if (!verify.ok) return json({ error: "Payment verification temporarily unavailable" }, verify.status >= 500 ? 503 : 409);
  if (!verified.status || verified.data?.status !== "success" || verified.data?.reference !== reference) {
    return json({ error: "Payment verification failed" }, 409);
  }
  const amountMinor = Number(verified.data.amount);
  if (!Number.isSafeInteger(amountMinor) || amountMinor <= 0) return json({ error: "Invalid provider amount" }, 409);
  const { data, error } = await admin.rpc("kp_process_paystack_webhook", {
    p_event_key: `paystack:charge.success:${reference}`,
    p_event_type: "charge.success",
    p_reference: reference,
    p_amount_minor: amountMinor,
    p_currency: String(verified.data.currency ?? ""),
    p_provider_transaction_id: String(verified.data.id ?? ""),
    p_payload_sha256: await sha256(raw),
  });
  if (error) {
    console.error("Atomic Paystack webhook processing failed", error.message);
    return json({ error: "Payment processing temporarily unavailable" }, 503);
  }
  if (data !== true) return json({ received: true, reconciliation_required: true });
  return json({ received: true });
}
export async function handleCheckoutRequest(req: Request) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!paystackKey || !secretKey) return json({ error: "Checkout service is not configured" }, 503);
  const path = new URL(req.url).pathname;
  try {
    if (path.endsWith("/webhook")) return await webhook(req);
    return await initialize(req);
  } catch (error) {
    console.error("checkout request failed", error);
    return json({ error: "Checkout service error" }, 500);
  }
}

if (import.meta.main) Deno.serve(handleCheckoutRequest);
