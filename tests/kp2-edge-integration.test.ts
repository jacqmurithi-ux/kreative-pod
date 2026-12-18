import { createClient } from "npm:@supabase/supabase-js@2";
import { handleCheckoutRequest } from "../supabase/functions/checkout/index.ts";
import { handleExpiryRequest } from "../supabase/functions/checkout-expiry/index.ts";
import { handleReconciliationRequest } from "../supabase/functions/reconciliation/index.ts";

const api = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const secret = Deno.env.get("PAYSTACK_WEBHOOK_SECRET")!;
const expirySecret = Deno.env.get("KP_EXPIRY_JOB_SECRET")!;
const watchdogSecret = Deno.env.get("KP_EXPIRY_WATCHDOG_SECRET")!;
let expiryFixtureRun = 0;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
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

async function createAdmin(role: "finance" | "operations" | "support" | "superadmin") {
  const email = `${role}-${crypto.randomUUID()}@kp2.test`;
  const password = "LocalTestPassword!2026";
  const { data, error } = await db.auth.admin.createUser({ email, password, email_confirm: true });
  if (error || !data.user) throw new Error(`Could not create ${role} test user: ${error?.message}`);
  const { error: roleError } = await db.from("kp_marketplace_admins").insert({ user_id: data.user.id, admin_role: role });
  if (roleError) throw roleError;
  const browser = createClient(api, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: session, error: loginError } = await browser.auth.signInWithPassword({ email, password });
  if (loginError || !session.session) throw new Error(`Could not sign in ${role} test user: ${loginError?.message}`);
  return { id: data.user.id, token: session.session.access_token, role };
}
async function reconciliation(token: string, method: "GET" | "POST", body?: Record<string, unknown>) {
  return await handleReconciliationRequest(new Request("http://local/functions/v1/reconciliation", {
    method, headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    ...(body ? { body: JSON.stringify(body) } : {}),
  }));
}
async function makeLatePaymentCase() {
  const variant = await makeVariant();
  const init = await checkout(variant);
  if (init.status !== 200) throw new Error("Could not initialize reconciliation fixture");
  const reference = (await init.json()).reference as string;
  const { error } = await db.from("kp_payment_attempts").update({ expires_at: new Date(Date.now() - 60_000).toISOString() }).eq("provider_reference", reference);
  if (error) throw error;
  const expired = await handleExpiryRequest(new Request("http://local/functions/v1/checkout-expiry", {
    method: "POST", headers: { authorization: `Bearer ${expirySecret}`, "content-type": "application/json" }, body: JSON.stringify({ limit: 100, scheduled_for: new Date(Math.floor(Date.now()/60000)*60000 - (++expiryFixtureRun * 60000)).toISOString() }),
  }));
  const expiredBody = await expired.json();
  if (expired.status !== 200 || expiredBody.expired_count !== 1) throw new Error("Could not expire reconciliation fixture");
  const successBody = JSON.stringify({ event: "charge.success", data: { reference } });
  const success = await webhook(reference, await signedHeader(successBody));
  if (success.status !== 200) throw new Error("Could not create late-success reconciliation fixture");
  const { data: row, error: rowError } = await db.from("kp_payment_reconciliations").select("id,order_id").eq("provider_reference", reference).single();
  if (rowError || !row) throw rowError ?? new Error("Reconciliation fixture was not created");
  return { id: row.id as string, orderId: row.order_id as string, variant, reference };
}

Deno.test("checkout Edge Function: Paystack HTTP, signature, verification, retries and stock safety", async () => {
  if (!api || !serviceKey || !secret || !expirySecret || !watchdogSecret || !anonKey) throw new Error("Local Supabase and test secrets must be provided");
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
    const { data: lateCase } = await db.from("kp_payment_reconciliations").select("id,order_id,provider_reference,status,case_type,amount_kes,currency").eq("provider_reference", lateRef).single();
    const { data: lateStock } = await db.from("kp_variant_inventory").select("on_hand,reserved").eq("variant_id", lateVariant).single();
    if (lateAttempt?.status !== "late_succeeded" || lateOrder?.status !== "cancelled" || lateCase?.status !== "pending" || lateCase?.case_type !== "late_success_after_expiry" || lateCase?.amount_kes !== 500 || lateCase?.currency !== "KES" || lateStock?.reserved !== 0 || lateStock?.on_hand !== 3) {
      throw new Error("Late payment was not safely queued without consuming stock or reopening the cancelled order");
    }
    const { data: lateAlert, error: lateAlertError } = await db.from("kp_ops_alert_outbox")
      .select("event,severity,status,dedupe_key").eq("dedupe_key", `late_payment_unresolved:${lateCase.id}`).single();
    if (lateAlertError || lateAlert?.event !== "late_payment_unresolved" || lateAlert?.severity !== "high" || lateAlert?.status !== "pending") {
      throw new Error("Late-payment reconciliation did not persist its deduplicated operational alert");
    }
    const duplicateLate = await webhook(lateRef, await signedHeader(lateBody));
    if (duplicateLate.status !== 200) throw new Error("Duplicate late-success webhook was not acknowledged");
    const { count: lateCaseCount } = await db.from("kp_payment_reconciliations").select("id", { count: "exact", head: true }).eq("provider_reference", lateRef);
    if (lateCaseCount !== 1) throw new Error("Duplicate late-success webhook created multiple reconciliation cases");

    // Audited two-person finance refund workflow through the actual admin Edge Function.
    const financeReviewer = await createAdmin("finance");
    const financeAuthorizer = await createAdmin("finance");
    const financeConfirmer = await createAdmin("finance");
    const operationsReviewer = await createAdmin("operations");
    const operationsApprover = await createAdmin("operations");
    const supportUser = await createAdmin("support");
    const { data: nonAdminUser, error: nonAdminError } = await db.auth.admin.createUser({
      email: `customer-${crypto.randomUUID()}@kp2.test`, password: "LocalTestPassword!2026", email_confirm: true,
    });
    if (nonAdminError || !nonAdminUser.user) throw nonAdminError ?? new Error("Could not create non-admin test user");
    const nonAdminClient = createClient(api, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: nonAdminSession, error: nonAdminLoginError } = await nonAdminClient.auth.signInWithPassword({
      email: nonAdminUser.user.email!, password: "LocalTestPassword!2026",
    });
    if (nonAdminLoginError || !nonAdminSession.session) throw nonAdminLoginError ?? new Error("Could not sign in non-admin test user");

    const forbiddenList = await reconciliation(nonAdminSession.session.access_token, "GET");
    if (forbiddenList.status !== 403) throw new Error("Non-admin user could read reconciliation queue");
    const supportList = await reconciliation(supportUser.token, "GET");
    if (supportList.status !== 403) throw new Error("Support role could read finance reconciliation queue");
    const queueResponse = await reconciliation(financeReviewer.token, "GET");
    const queueData = await queueResponse.json();
    if (queueResponse.status !== 200 || queueData.actor_role !== "finance" || !queueData.cases.some((item: any) => item.id === lateCase.id)) {
      throw new Error("Finance administrator could not list reconciliation cases");
    }

    const reviewRefund = await reconciliation(financeReviewer.token, "POST", {
      case_id: lateCase.id, action: "review", note: "Reviewed provider verification and order cancellation evidence.",
    });
    if (reviewRefund.status !== 200) throw new Error(`Finance review failed: ${await reviewRefund.text()}`);
    const selfApprove = await reconciliation(financeReviewer.token, "POST", {
      case_id: lateCase.id, action: "authorize_refund", note: "Attempted self approval should be blocked.",
    });
    if (selfApprove.status !== 403) throw new Error("A reviewer was able to authorise their own refund");
    const wrongRoleRefund = await reconciliation(operationsApprover.token, "POST", {
      case_id: lateCase.id, action: "authorize_refund", note: "Operations cannot authorise a refund.",
    });
    if (wrongRoleRefund.status !== 403) throw new Error("Operations role was able to authorise a refund");
    const authorizeRefund = await reconciliation(financeAuthorizer.token, "POST", {
      case_id: lateCase.id, action: "authorize_refund", note: "Refund approved after independent finance review.",
    });
    if (authorizeRefund.status !== 200) throw new Error(`Finance refund authorisation failed: ${await authorizeRefund.text()}`);
    const { data: refundAlert, error: refundAlertError } = await db.from("kp_ops_alert_outbox")
      .select("event,severity,status,dedupe_key").eq("dedupe_key", `refund_awaiting_confirmation:${lateCase.id}`).single();
    if (refundAlertError || refundAlert?.event !== "refund_awaiting_confirmation" || refundAlert?.severity !== "high" || refundAlert?.status !== "pending") {
      throw new Error("Refund authorisation did not persist its awaiting-confirmation alert");
    }
    const samePersonConfirm = await reconciliation(financeAuthorizer.token, "POST", {
      case_id: lateCase.id, action: "confirm_refund", note: "Same-person confirmation must be rejected.", provider_refund_reference: "RF-SAME",
    });
    if (samePersonConfirm.status !== 403) throw new Error("Refund authoriser was able to confirm their own refund");
    const missingRefundRef = await reconciliation(financeConfirmer.token, "POST", {
      case_id: lateCase.id, action: "confirm_refund", note: "Refund confirmation missing provider evidence.",
    });
    if (missingRefundRef.status !== 409) throw new Error("Refund was marked complete without Paystack refund reference");
    const confirmRefund = await reconciliation(financeConfirmer.token, "POST", {
      case_id: lateCase.id, action: "confirm_refund", note: "Paystack dashboard refund independently verified.",
      provider_refund_reference: "RFD-KP2-LOCAL-001",
    });
    if (confirmRefund.status !== 200) throw new Error(`Independent refund confirmation failed: ${await confirmRefund.text()}`);
    const { data: refundCase } = await db.from("kp_payment_reconciliations")
      .select("status,reviewed_by,authorized_by,resolved_by,provider_refund_reference")
      .eq("id", lateCase.id).single();
    const { data: refundedOrder } = await db.from("kp_orders").select("status").eq("id", lateCase.order_id).single();
    const { data: reversedAttempt } = await db.from("kp_payment_attempts").select("status").eq("provider_reference", lateCase.provider_reference).single();
    const { data: refundedCreatorOrders } = await db.from("kp_creator_orders").select("status").eq("order_id", lateCase.order_id);
    if (refundCase?.status !== "refunded" || refundCase.reviewed_by !== financeReviewer.id ||
        refundCase.authorized_by !== financeAuthorizer.id || refundCase.resolved_by !== financeConfirmer.id ||
        refundCase.provider_refund_reference !== "RFD-KP2-LOCAL-001" ||
        refundedOrder?.status !== "refunded" || reversedAttempt?.status !== "reversed" ||
        !refundedCreatorOrders?.length || refundedCreatorOrders.some((row: any) => row.status !== "refunded")) {
      throw new Error("Refund case did not reconcile payment/order states and separate reviewer, authoriser and confirmer identities");
    }
    const { data: refundEvents, error: refundEventsError } = await db.from("kp_payment_reconciliation_events")
      .select("action,from_status,to_status,actor_user_id").eq("reconciliation_id", lateCase.id).order("created_at");
    if (refundEventsError || refundEvents?.length !== 3 ||
        refundEvents[0].action !== "review" || refundEvents[1].action !== "authorize_refund" || refundEvents[2].action !== "confirm_refund") {
      throw new Error("Refund audit trail is incomplete or out of order");
    }
    const { count: globalAuditCount } = await db.from("kp_audit_events").select("id", { count: "exact", head: true })
      .eq("entity_id", lateCase.id).eq("entity_type", "payment_reconciliation");
    if (globalAuditCount !== 3) throw new Error("Global audit log did not record each refund workflow action");
    const { error: immutableError } = await db.from("kp_payment_reconciliation_events")
      .update({ note: "tampered" }).eq("reconciliation_id", lateCase.id);
    if (!immutableError) throw new Error("Append-only reconciliation audit event could be modified");

    // Operations fulfilment requires a different reviewer/approver and rechecks stock atomically.
    const fulfilmentCase = await makeLatePaymentCase();
    const reviewFulfilment = await reconciliation(operationsReviewer.token, "POST", {
      case_id: fulfilmentCase.id, action: "review", note: "Reviewed late payment and cancellation records.",
    });
    if (reviewFulfilment.status !== 200) throw new Error("Operations review failed");
    const wrongRoleFulfilment = await reconciliation(financeAuthorizer.token, "POST", {
      case_id: fulfilmentCase.id, action: "authorize_fulfilment", note: "Finance cannot authorise fulfilment.",
    });
    if (wrongRoleFulfilment.status !== 403) throw new Error("Finance role was able to authorise fulfilment");
    const selfFulfilment = await reconciliation(operationsReviewer.token, "POST", {
      case_id: fulfilmentCase.id, action: "authorize_fulfilment", note: "Self approval must be rejected.",
    });
    if (selfFulfilment.status !== 403) throw new Error("Operations reviewer was able to approve their own fulfilment");
    const { error: stockZeroError } = await db.from("kp_variant_inventory").update({ on_hand: 0 }).eq("variant_id", fulfilmentCase.variant);
    if (stockZeroError) throw stockZeroError;
    const noStock = await reconciliation(operationsApprover.token, "POST", {
      case_id: fulfilmentCase.id, action: "authorize_fulfilment", note: "Attempted recovery while stock is unavailable.",
    });
    if (noStock.status !== 409) throw new Error("Fulfilment was authorised without available inventory");
    const { data: blockedAlert, error: blockedAlertError } = await db.from("kp_ops_alert_outbox")
      .select("event,severity,status,dedupe_key,attributes")
      .eq("dedupe_key", `fulfilment_blocked:${fulfilmentCase.id}`).single();
    if (blockedAlertError || blockedAlert?.event !== "fulfilment_blocked" || blockedAlert?.severity !== "high" ||
        blockedAlert?.status !== "pending" || blockedAlert?.attributes?.reason !== "inventory_unavailable") {
      throw new Error("Blocked fulfilment did not persist its deduplicated operational alert");
    }
    const { data: stillCancelled } = await db.from("kp_orders").select("status").eq("id", fulfilmentCase.orderId).single();
    const { data: stillPendingCase } = await db.from("kp_payment_reconciliations").select("status").eq("id", fulfilmentCase.id).single();
    if (stillCancelled?.status !== "cancelled" || stillPendingCase?.status !== "under_review") {
      throw new Error("Failed fulfilment attempt partially changed order or reconciliation state");
    }
    const { error: restoreStockError } = await db.from("kp_variant_inventory").update({ on_hand: 3 }).eq("variant_id", fulfilmentCase.variant);
    if (restoreStockError) throw restoreStockError;
    const approveFulfilment = await reconciliation(operationsApprover.token, "POST", {
      case_id: fulfilmentCase.id, action: "authorize_fulfilment", note: "Stock rechecked and fulfilment recovery approved.",
    });
    if (approveFulfilment.status !== 200) throw new Error(`Operations fulfilment authorisation failed: ${await approveFulfilment.text()}`);
    const { data: fulfilledOrder } = await db.from("kp_orders").select("status").eq("id", fulfilmentCase.orderId).single();
    const { data: fulfilledCreatorOrders } = await db.from("kp_creator_orders").select("status").eq("order_id", fulfilmentCase.orderId);
    const { data: consumedStock } = await db.from("kp_variant_inventory").select("on_hand,reserved").eq("variant_id", fulfilmentCase.variant).single();
    const { data: fulfilmentState } = await db.from("kp_payment_reconciliations").select("status,reviewed_by,authorized_by").eq("id", fulfilmentCase.id).single();
    if (fulfilledOrder?.status !== "paid" || !fulfilledCreatorOrders?.length ||
        fulfilledCreatorOrders.some((row: any) => row.status !== "paid") ||
        consumedStock?.on_hand !== 2 || consumedStock?.reserved !== 0 ||
        fulfilmentState?.status !== "fulfilment_authorized" ||
        fulfilmentState.reviewed_by !== operationsReviewer.id || fulfilmentState.authorized_by !== operationsApprover.id) {
      throw new Error("Authorised fulfilment did not atomically restore order state and consume stock");
    }
    const { count: fulfilmentAuditCount } = await db.from("kp_payment_reconciliation_events")
      .select("id", { count: "exact", head: true }).eq("reconciliation_id", fulfilmentCase.id);
    if (fulfilmentAuditCount !== 2) throw new Error("Fulfilment review/approval audit trail is incomplete");

    // A provider HTTP failure must also release reservations.
    mockMode = "http-failure";
    const httpFailVariant = await makeVariant();
    const httpFail = await checkout(httpFailVariant);
    if (httpFail.status !== 502) throw new Error("Provider HTTP failure was not surfaced as 502");
    const { data: httpFailStock } = await db.from("kp_variant_inventory").select("reserved").eq("variant_id", httpFailVariant).single();
    if (httpFailStock?.reserved !== 0) throw new Error("Provider HTTP failure left stock reserved");

    // Exercise the durable alert outbox through its actual local HTTP receiver, including recovery.
    const { error: deferOldAlertsError } = await db.from("kp_ops_alert_outbox")
      .update({ next_attempt_at: new Date(Date.now() + 60 * 60_000).toISOString() })
      .eq("status", "pending");
    if (deferOldAlertsError) throw deferOldAlertsError;
    const alertDedupe = `ci-http-outbox-recovery:${crypto.randomUUID()}`;
    const { data: alertId, error: enqueueError } = await db.rpc("kp_enqueue_ops_alert", {
      p_dedupe_key: alertDedupe,
      p_event: "expiry_invocation_failed",
      p_severity: "critical",
      p_environment: "LOCAL-REHEARSAL",
      p_summary: "Synthetic alert used to verify delivery recovery.",
      p_attributes: { error_code: "XX000" },
    });
    if (enqueueError || !alertId) throw enqueueError ?? new Error("Could not enqueue HTTP outbox fixture");

    let receiverMode: "reject" | "accept" = "reject";
    let receiverPort = 0;
    const receivedAlerts: Record<string, unknown>[] = [];
    const receiver = Deno.serve({
      hostname: "127.0.0.1",
      port: 0,
      onListen: (address) => { receiverPort = address.port; },
    }, async (request) => {
      if (request.headers.get("authorization") !== "Bearer local_alert_receiver_secret") {
        return new Response("unauthorized", { status: 401 });
      }
      receivedAlerts.push(await request.json());
      return new Response(receiverMode === "accept" ? "acknowledged" : "temporarily unavailable", {
        status: receiverMode === "accept" ? 200 : 503,
      });
    });
    const previousAlertUrl = Deno.env.get("KP_ALERT_WEBHOOK_URL");
    const previousAlertSecret = Deno.env.get("KP_ALERT_WEBHOOK_SECRET");
    try {
      if (!receiverPort) throw new Error("Local alert receiver did not bind an ephemeral port");
      Deno.env.set("KP_ALERT_WEBHOOK_URL", `http://127.0.0.1:${receiverPort}/alerts`);
      Deno.env.set("KP_ALERT_WEBHOOK_SECRET", "local_alert_receiver_secret");
      const watchdogRequest = () => handleExpiryRequest(new Request("http://local/functions/v1/checkout-expiry", {
        method: "POST",
        headers: { authorization: `Bearer ${watchdogSecret}`, "content-type": "application/json" },
        body: JSON.stringify({ mode: "watchdog", limit: 100 }),
      }));
      const unavailableDelivery = await watchdogRequest();
      if (unavailableDelivery.status !== 200) throw new Error("Watchdog failed while receiver was unavailable");
      const { data: deferredAlert, error: deferredAlertError } = await db.from("kp_ops_alert_outbox")
        .select("status,attempt_count,last_error_code").eq("id", alertId).single();
      if (deferredAlertError || deferredAlert?.status !== "pending" ||
          deferredAlert.attempt_count !== 1 || deferredAlert.last_error_code !== "receiver_unavailable") {
        throw new Error("Alert delivery failure was not durably deferred for retry");
      }

      const { error: makeRetryDueError } = await db.from("kp_ops_alert_outbox")
        .update({ next_attempt_at: new Date(Date.now() - 1000).toISOString() }).eq("id", alertId);
      if (makeRetryDueError) throw makeRetryDueError;
      receiverMode = "accept";
      const recoveredDelivery = await watchdogRequest();
      if (recoveredDelivery.status !== 200) throw new Error("Watchdog failed while recovering alert delivery");
      const { data: deliveredAlert, error: deliveredAlertError } = await db.from("kp_ops_alert_outbox")
        .select("status,attempt_count,delivered_at").eq("id", alertId).single();
      if (deliveredAlertError || deliveredAlert?.status !== "delivered" ||
          deliveredAlert.attempt_count !== 2 || !deliveredAlert.delivered_at) {
        throw new Error("Alert outbox did not recover and persist receiver acknowledgement");
      }
      if (receivedAlerts.length < 2) throw new Error("Local receiver did not observe both failed and recovered delivery attempts");
    } finally {
      if (previousAlertUrl === undefined) Deno.env.delete("KP_ALERT_WEBHOOK_URL");
      else Deno.env.set("KP_ALERT_WEBHOOK_URL", previousAlertUrl);
      if (previousAlertSecret === undefined) Deno.env.delete("KP_ALERT_WEBHOOK_SECRET");
      else Deno.env.set("KP_ALERT_WEBHOOK_SECRET", previousAlertSecret);
      await receiver.shutdown();
    }
  } finally {
    await mockServer.shutdown();
  }
});
