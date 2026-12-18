import { createClient } from "npm:@supabase/supabase-js@2";
import { handleCheckoutRequest } from "../supabase/functions/checkout/index.ts";
import { handleExpiryRequest } from "../supabase/functions/checkout-expiry/index.ts";

const api = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const secret = Deno.env.get("PAYSTACK_WEBHOOK_SECRET")!;
const expirySecret = Deno.env.get("KP_EXPIRY_JOB_SECRET")!;
const db = createClient(api, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

let mockMode = "success";
let verifyMode = "success";
let lastReference = "";
let mockServer: Deno.HttpServer;

function startMock() {
  mockServer = Deno.serve({ hostname: "127.0.0.1", port: 9199, onListen() {} }, async (req) => {
    const path = new URL(req.url).pathname;
    if (path === "/transaction/initialize" && req.method === "POST") {
      const body = await req.json();
      lastReference = body.reference;
      if (mockMode === "http-failure") return Response.json({ status: false, message: "simulated provider failure" }, { status: 502 });
      return Response.json({ status: true, data: { authorization_url: "https://checkout.test/authorize", reference: body.reference } });
    }
    if (path.startsWith("/transaction/verify/")) {
      if (verifyMode === "unavailable") return new Response("temporarily unavailable", { status: 503 });
      const status = verifyMode === "failed" ? "failed" : "success";
      const amount = verifyMode === "wrong-amount" ? 49900 : 50000;
      const currency = verifyMode === "wrong-currency" ? "USD" : "KES";
      const reference = verifyMode === "wrong-reference" ? "KP2-WRONG" : decodeURIComponent(path.split("/").at(-1)!);
      return Response.json({ status: true, data: { status, amount, currency, reference } });
    }
    return Response.json({ message: "not found" }, { status: 404 });
  });
}

async function hmac(value: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const bytes = new TextEncoder().encode(value);
  const signature = await crypto.subtle.sign("HMAC", key, bytes);
  return [...new Uint8Array(signature)].map(x => x.toString(16).padStart(2, "0")).join("");
}
async function signedHeader(body: string, timestamp = Math.floor(Date.now() / 1000)) {
  const signature = await hmac(`${timestamp}.${body}`);
  return `t=${timestamp},v1=whk_test:${signature}`;
}
async function makeVariant() {
  const creator = crypto.randomUUID(), product = crypto.randomUUID(), variant = crypto.randomUUID();
  const { error: ce } = await db.from("kp_creators").insert({ id: creator, display_name: "Edge Test Creator", slug: `edge-${creator.slice(0,8)}`, status: "active" });
  if (ce) throw ce;
  const { error: pe } = await db.from("kp_products").insert({ id: product, creator_id: creator, title: "Edge Test Product", slug: `edge-${product.slice(0,8)}`, price_kes: 500, status: "published" });
  if (pe) throw pe;
  const { error: ve } = await db.from("kp_product_variants").insert({ id: variant, product_id: product, title: "Default", active: true });
  if (ve) throw ve;
  const { error: ie } = await db.from("kp_variant_inventory").insert({ variant_id: variant, on_hand: 3, reserved: 0 });
  if (ie) throw ie;
  return variant;
}
async function checkout(variant: string) {
  return await handleCheckoutRequest(new Request("http://local/functions/v1/checkout", {
    method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ email: "edge-test@example.com", items: [{ variant_id: variant, quantity: 1 }] }),
  }));
}
async function webhook(reference: string, signature?: string) {
  const body = JSON.stringify({ event: "charge.success", data: { reference } });
  return await handleCheckoutRequest(new Request("http://local/functions/v1/checkout/webhook", {
    method: "POST", headers: { "content-type": "application/json", ...(signature ? { "paystack-signature": signature } : {}) }, body,
  }));
}

Deno.test("checkout Edge Function: Paystack HTTP, signature, verification, retries and stock safety", async () => {
  if (!api || !serviceKey || !secret || !expirySecret) throw new Error("Local Supabase and test secrets must be provided");
  startMock();
  try {
    // A connection failure during initialization must cancel the order and release its reservation.
    const failedVariant = await makeVariant();
    await mockServer.shutdown();
    const networkFailure = await checkout(failedVariant);
    if (networkFailure.status !== 502) throw new Error(`Expected network failure 502, got ${networkFailure.status}`);
    const { data: failedStock } = await db.from("kp_variant_inventory").select("reserved").eq("variant_id", failedVariant).single();
    if (failedStock?.reserved !== 0) throw new Error("Network failure left stock reserved");

    // Successful initialization and webhook verification run through the exported production handler.
    startMock();
    const variant = await makeVariant();
    const initialized = await checkout(variant);
    if (initialized.status !== 200) throw new Error(`Initialization failed: ${initialized.status} ${await initialized.text()}`);
    const initBody = await initialized.json();
    const reference = initBody.reference as string;
    const body = JSON.stringify({ event: "charge.success", data: { reference } });

    const invalid = await webhook(reference, "0".repeat(128));
    if (invalid.status !== 401) throw new Error("Invalid signature was accepted");
    const expired = await webhook(reference, await signedHeader(body, Math.floor(Date.now()/1000)-301));
    if (expired.status !== 401) throw new Error("Expired webhook signature was accepted");

    verifyMode = "unavailable";
    const unavailable = await webhook(reference, await signedHeader(body));
    if (unavailable.status !== 503) throw new Error(`Verification outage should return 503, got ${unavailable.status}`);
    const { data: pendingStock } = await db.from("kp_variant_inventory").select("reserved,on_hand").eq("variant_id", variant).single();
    if (pendingStock?.reserved !== 1 || pendingStock?.on_hand !== 3) throw new Error("Unverified payment changed inventory");

    verifyMode = "success";
    const accepted = await webhook(reference, await signedHeader(body));
    if (accepted.status !== 200) throw new Error(`Valid webhook failed: ${accepted.status}`);
    const duplicate = await webhook(reference, await signedHeader(body));
    if (duplicate.status !== 200) throw new Error("Duplicate webhook was not safely acknowledged");
    const { data: paidStock } = await db.from("kp_variant_inventory").select("reserved,on_hand").eq("variant_id", variant).single();
    if (paidStock?.reserved !== 0 || paidStock?.on_hand !== 2) throw new Error("Duplicate webhook changed stock more than once");

    // Wrong amount, currency, reference, or transaction status must never finalize an order.
    for (const mismatch of ["wrong-amount", "wrong-currency", "wrong-reference", "failed"]) {
      const mismatchVariant = await makeVariant();
      const mismatchInit = await checkout(mismatchVariant);
      if (mismatchInit.status !== 200) throw new Error(`Could not initialize mismatch fixture: ${mismatchInit.status}`);
      const mismatchRef = (await mismatchInit.json()).reference as string;
      verifyMode = mismatch;
      const rejected = await webhook(mismatchRef, await signedHeader(JSON.stringify({ event: "charge.success", data: { reference: mismatchRef } })));
      if (rejected.status !== 409) throw new Error(`${mismatch} verification was not rejected: ${rejected.status}`);
      const { data: unchanged } = await db.from("kp_variant_inventory").select("reserved,on_hand").eq("variant_id", mismatchVariant).single();
      if (unchanged?.reserved !== 1 || unchanged?.on_hand !== 3) throw new Error(`${mismatch} payment altered inventory`);
    }
    verifyMode = "success";

    // Expired reservations are released by the service-only expiry worker.
    // A later verified success is captured for manual reconciliation, never auto-fulfilled.
    const lateVariant = await makeVariant();
    const lateInit = await checkout(lateVariant);
    if (lateInit.status !== 200) throw new Error("Could not initialize late-payment fixture");
    const lateRef = (await lateInit.json()).reference as string;
    const { error: expirySetupError } = await db.from("kp_payment_attempts")
      .update({ expires_at: new Date(Date.now() - 60_000).toISOString() })
      .eq("provider_reference", lateRef);
    if (expirySetupError) throw expirySetupError;
    const unauthorizedExpiry = await handleExpiryRequest(new Request("http://local/functions/v1/checkout-expiry", { method: "POST" }));
    if (unauthorizedExpiry.status !== 401) throw new Error("Unauthenticated expiry worker request was accepted");
    const expiryResponse = await handleExpiryRequest(new Request("http://local/functions/v1/checkout-expiry", {
      method: "POST", headers: { authorization: `Bearer ${expirySecret}`, "content-type": "application/json" }, body: JSON.stringify({ limit: 100 }),
    }));
    const expiryResult = await expiryResponse.json();
    if (expiryResponse.status !== 200 || expiryResult.expired_count !== 1) throw new Error(`Expiry worker did not expire exactly one checkout: ${expiryResult.error ?? expiryResult.expired_count}`);
    const { data: expiredAttempt } = await db.from("kp_payment_attempts").select("status,order_id").eq("provider_reference", lateRef).single();
    const { data: expiredOrder } = await db.from("kp_orders").select("status").eq("id", expiredAttempt!.order_id).single();
    const { data: expiredStock } = await db.from("kp_variant_inventory").select("on_hand,reserved").eq("variant_id", lateVariant).single();
    if (expiredAttempt?.status !== "expired" || expiredOrder?.status !== "cancelled" || expiredStock?.reserved !== 0 || expiredStock?.on_hand !== 3) {
      throw new Error("Expiry did not cancel the unpaid order and release its reservation");
    }

    const lateBody = JSON.stringify({ event: "charge.success", data: { reference: lateRef } });
    const lateSuccess = await webhook(lateRef, await signedHeader(lateBody));
    if (lateSuccess.status !== 200) throw new Error(`Late successful payment was not acknowledged: ${lateSuccess.status}`);
    const { data: lateAttempt } = await db.from("kp_payment_attempts").select("status").eq("provider_reference", lateRef).single();
    const { data: lateOrder } = await db.from("kp_orders").select("status").eq("id", expiredAttempt!.order_id).single();
    const { data: lateCase } = await db.from("kp_payment_reconciliations").select("status,case_type,amount_kes,currency").eq("provider_reference", lateRef).single();
    const { data: lateStock } = await db.from("kp_variant_inventory").select("on_hand,reserved").eq("variant_id", lateVariant).single();
    if (lateAttempt?.status !== "late_succeeded" || lateOrder?.status !== "cancelled" || lateCase?.status !== "pending" || lateCase?.case_type !== "late_success_after_expiry" || lateCase?.amount_kes !== 500 || lateCase?.currency !== "KES" || lateStock?.reserved !== 0 || lateStock?.on_hand !== 3) {
      throw new Error("Late payment was not safely queued without consuming stock or reopening the cancelled order");
    }
    const duplicateLate = await webhook(lateRef, await signedHeader(lateBody));
    if (duplicateLate.status !== 200) throw new Error("Duplicate late-success webhook was not acknowledged");
    const { count: lateCaseCount } = await db.from("kp_payment_reconciliations").select("id", { count: "exact", head: true }).eq("provider_reference", lateRef);
    if (lateCaseCount !== 1) throw new Error("Duplicate late-success webhook created multiple reconciliation cases");

    // A provider HTTP failure must also release reservations.
    mockMode = "http-failure";
    const httpFailVariant = await makeVariant();
    const httpFail = await checkout(httpFailVariant);
    if (httpFail.status !== 502) throw new Error("Provider HTTP failure was not surfaced as 502");
    const { data: httpFailStock } = await db.from("kp_variant_inventory").select("reserved").eq("variant_id", httpFailVariant).single();
    if (httpFailStock?.reserved !== 0) throw new Error("Provider HTTP failure left stock reserved");
  } finally {
    await mockServer.shutdown();
  }
});
