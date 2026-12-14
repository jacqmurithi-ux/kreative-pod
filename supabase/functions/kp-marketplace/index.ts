import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const origins = new Set(
  (Deno.env.get("KP_ALLOWED_ORIGINS") || "https://timauunionfc.co.ke,https://www.timauunionfc.co.ke")
    .split(",").map((v) => v.trim()).filter(Boolean),
);
const headers = (origin: string | null) => ({
  ...(origin && origins.has(origin) ? { "Access-Control-Allow-Origin": origin, "Vary": "Origin" } : {}),
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, idempotency-key, x-paystack-signature",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
});
const reply = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), { status, headers: headers(origin) });

const hex = (bytes: ArrayBuffer) =>
  [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const sha256 = async (value: string | Uint8Array) => {
  const bytes = typeof value === "string" ? new TextEncoder().encode(value) : value;
  return hex(await crypto.subtle.digest("SHA-256", new Uint8Array(bytes).buffer as ArrayBuffer));
};
const equalConstantTime = (a: string, b: string) => {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
};
const paystackSignature = async (raw: Uint8Array, secret: string) => {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", key, new Uint8Array(raw).buffer as ArrayBuffer));
};

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !origins.has(origin)) return new Response("Origin not allowed", { status: 403 });
    return new Response("ok", { headers: headers(origin) });
  }
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405, origin);
  if (origin && !origins.has(origin)) return reply({ error: "Origin not allowed" }, 403, origin);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const paystackSecret = Deno.env.get("KP_PAYSTACK_SECRET_KEY");
  const turnstileSecret = Deno.env.get("KP_TURNSTILE_SECRET_KEY");
  const callbackUrl = Deno.env.get("KP_CALLBACK_URL");
  if (!supabaseUrl || !serviceKey || !paystackSecret) {
    return reply({ error: "Marketplace payment service is not configured" }, 503, origin);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const raw = new Uint8Array(await req.arrayBuffer());
  const suppliedSignature = req.headers.get("x-paystack-signature");

  const verifyPaystack = async (reference: string, expectedAmountKes: number) => {
    const response = await fetch(
      "https://api.paystack.co/transaction/verify/" + encodeURIComponent(reference),
      { headers: { Authorization: "Bearer " + paystackSecret } },
    );
    const result = await response.json();
    if (!response.ok || !result.status || !result.data) throw new Error("Payment verification unavailable");
    const data = result.data;
    if (data.status !== "success" || data.reference !== reference || data.currency !== "KES" ||
        !Number.isSafeInteger(Number(data.amount)) || Number(data.amount) !== expectedAmountKes * 100) {
      throw new Error("Payment verification did not match the order");
    }
    return data;
  };

  const finalizeReference = async (reference: string, eventId: string, payloadHash: string) => {
    if (!reference.startsWith("KP_")) throw new Error("Unknown marketplace payment reference");
    const { data: payment, error: paymentError } = await admin
      .from("kp_payments").select("id,order_id,amount_kes,provider_reference")
      .eq("provider_reference", reference).maybeSingle();
    if (paymentError) throw paymentError;
    if (!payment || payment.provider_reference !== reference) throw new Error("Unknown marketplace payment reference");

    const verified = await verifyPaystack(reference, Number(payment.amount_kes));
    const { data, error } = await admin.rpc("kp_record_verified_payment", {
      p_provider_event_id: eventId,
      p_payload_sha256: payloadHash,
      p_provider_reference: reference,
      p_amount_kes: Number(payment.amount_kes),
      p_currency: "KES",
      p_state: "verified",
      p_provider_verified_at: verified.paid_at ? new Date(verified.paid_at).toISOString() : new Date().toISOString(),
    });
    if (error) throw error;
    return data;
  };

  // Paystack webhook: signature over the exact raw request body, then server-side
  // transaction verification before any database finalization.
  if (suppliedSignature) {
    const expected = await paystackSignature(raw, paystackSecret);
    if (!equalConstantTime(expected, suppliedSignature.toLowerCase())) {
      return reply({ error: "Invalid webhook signature" }, 401, origin);
    }
    let event: any;
    try { event = JSON.parse(new TextDecoder().decode(raw)); }
    catch { return reply({ error: "Invalid webhook payload" }, 400, origin); }
    if (event.event !== "charge.success") return reply({ received: true, ignored: true }, 200, origin);
    const reference = String(event.data?.reference || "");
    const eventId = "paystack:" + String(event.data?.id || reference) + ":" + String(event.event);
    try {
      const result = await finalizeReference(reference, eventId, await sha256(raw));
      return reply({ received: true, result }, 200, origin);
    } catch {
      return reply({ error: "Marketplace payment could not be finalized" }, 400, origin);
    }
  }

  let body: any;
  try { body = JSON.parse(new TextDecoder().decode(raw)); }
  catch { return reply({ error: "Invalid request" }, 400, origin); }

  if (body.action === "verify") {
    try {
      const reference = String(body.reference || "");
      const result = await finalizeReference(reference, "return:" + reference, await sha256(raw));
      return reply({ verified: true, result }, 200, origin);
    } catch {
      return reply({ error: "Payment is not verified yet" }, 400, origin);
    }
  }

  if (body.action === "production_complete") {
    const authorization = req.headers.get("authorization") || "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({ error: "Sign in to update production status" }, 401, origin);
    }
    const authClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userError } = await authClient.auth.getUser(authorization.slice(7));
    if (userError || !userData.user) {
      return reply({ error: "Your session could not be verified" }, 401, origin);
    }
    const creatorOrderId = String(body.creator_order_id || "");
    const reason = String(body.reason || "").trim();
    const evidenceReference = body.evidence_reference == null ? null : String(body.evidence_reference);
    if (!/^[0-9a-f-]{36}$/i.test(creatorOrderId) || !reason || reason.length > 500 ||
        (evidenceReference !== null && evidenceReference.length > 500)) {
      return reply({ error: "Invalid production completion details" }, 400, origin);
    }
    const { data, error } = await admin.rpc("kp_mark_production_complete", {
      p_creator_order_id: creatorOrderId,
      p_actor_user_id: userData.user.id,
      p_reason: reason,
      p_evidence_reference: evidenceReference,
    });
    if (error) {
      return reply({ error: "Production completion could not be recorded" }, 409, origin);
    }
    return reply({ production_completed: true, result: data }, 200, origin);
  }

  if (body.action !== "initialize") return reply({ error: "Unsupported action" }, 400, origin);
  if (!turnstileSecret || !callbackUrl) {
    return reply({ error: "Marketplace checkout protection or callback URL is not configured" }, 503, origin);
  }

  try {
    const captchaToken = String(body.captcha_token || "");
    if (!captchaToken) return reply({ error: "Complete the security check" }, 400, origin);
    const captcha = new URLSearchParams({ secret: turnstileSecret, response: captchaToken });
    const forwardedFor = req.headers.get("cf-connecting-ip") || req.headers.get("x-forwarded-for");
    if (forwardedFor) captcha.set("remoteip", forwardedFor.split(",")[0].trim());
    const captchaResponse = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: captcha,
    });
    const captchaResult = await captchaResponse.json();
    if (!captchaResponse.ok || captchaResult.success !== true) {
      return reply({ error: "Security check failed. Please try again." }, 400, origin);
    }

    if (!Array.isArray(body.items) || body.items.length < 1 || body.items.length > 50) {
      return reply({ error: "Invalid checkout items" }, 400, origin);
    }
    const items = body.items.map((item: any) => ({
      product_id: String(item.product_id || ""),
      quantity: Number(item.quantity),
    }));
    if (items.some((item: any) => !/^[0-9a-f-]{36}$/i.test(item.product_id) ||
        !Number.isSafeInteger(item.quantity) || item.quantity < 1 || item.quantity > 100)) {
      return reply({ error: "Invalid product or quantity" }, 400, origin);
    }
    items.sort((a: any, b: any) => a.product_id.localeCompare(b.product_id));

    const email = String(body.customer_email || "").trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
      return reply({ error: "A valid customer email is required" }, 400, origin);
    }
    const idempotencyKey = String(req.headers.get("idempotency-key") || body.idempotency_key || "");
    if (!idempotencyKey || idempotencyKey.length > 200) {
      return reply({ error: "A valid idempotency key is required" }, 400, origin);
    }

    let customerUserId: string | null = null;
    const authorization = req.headers.get("authorization") || "";
    if (authorization.startsWith("Bearer ")) {
      const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
      if (!anonKey) return reply({ error: "Authentication verification is unavailable" }, 503, origin);
      const authClient = createClient(supabaseUrl, anonKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data: userData, error: userError } = await authClient.auth.getUser(authorization.slice(7));
      if (userError || !userData.user?.email || userData.user.email.toLowerCase() !== email) {
        return reply({ error: "Sign-in email must match the checkout email" }, 401, origin);
      }
      customerUserId = userData.user.id;
    }

    await admin.rpc("kp_expire_inventory_reservations", { p_now: new Date().toISOString() });
    const requestCanonical = JSON.stringify({ items, email, customer_user_id: customerUserId });
    const scopeHash = await sha256(customerUserId || email);
    const requestHash = await sha256(requestCanonical);
    const { data: checkout, error: checkoutError } = await admin.rpc("kp_create_checkout", {
      p_items: items,
      p_customer_user_id: customerUserId,
      p_customer_email: email,
      p_scope_sha256: scopeHash,
      p_idempotency_key: idempotencyKey,
      p_request_sha256: requestHash,
    });
    if (checkoutError || !checkout?.order_id) throw new Error("Checkout could not be created");

    const orderId = String(checkout.order_id);
    const [{ data: payment, error: paymentError }, { data: order, error: orderError }] = await Promise.all([
      admin.from("kp_payments").select("provider_reference,amount_kes").eq("order_id", orderId).single(),
      admin.from("kp_orders").select("order_number").eq("id", orderId).single(),
    ]);
    if (paymentError || orderError || !payment || !order) throw new Error("Checkout details unavailable");

    const initializedResponse = await fetch("https://api.paystack.co/transaction/initialize", {
      method: "POST",
      headers: { Authorization: "Bearer " + paystackSecret, "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        amount: Number(payment.amount_kes) * 100,
        currency: "KES",
        reference: payment.provider_reference,
        callback_url: callbackUrl,
        metadata: {
          type: "kreative_pod_marketplace",
          order_id: orderId,
          order_number: order.order_number,
        },
      }),
    });
    const initialized = await initializedResponse.json();
    if (!initializedResponse.ok || initialized.status !== true || !initialized.data?.authorization_url) {
      throw new Error("Payment initialization failed");
    }
    return reply({
      authorization_url: initialized.data.authorization_url,
      reference: payment.provider_reference,
      order_number: order.order_number,
      replayed: checkout.replayed === true,
    }, 200, origin);
  } catch {
    return reply({ error: "Checkout could not be started. Please retry safely." }, 400, origin);
  }
});
