import { sendOperationalAlert } from "../supabase/functions/_shared/ops-alerts.ts";

const base = {
  event: "expiry_invocation_failed" as const,
  severity: "critical" as const,
  environment: "LOCAL-REHEARSAL",
  occurred_at: "2026-12-18T00:00:00.000Z",
  correlation_id: "run-test-001",
  summary: "Expiry worker failed; retry required.",
};

Deno.test("operational alert sends authenticated, redacted event to test receiver", async () => {
  let captured: Request | undefined;
  const ok = await sendOperationalAlert({
    ...base,
    attributes: {
      error_code: "XX000",
      batch_count: 2,
      safe_label: "local test",
      customer_email: "private@example.com",
      bearer_token: "must-not-leak",
      bad_key: "contains\nnewline",
    },
  }, {
    url: "http://127.0.0.1/alerts",
    token: "test-only-secret",
    fetcher: async (input, init) => {
      captured = new Request(input, init);
      return new Response("accepted", { status: 202 });
    },
  });
  if (!ok || !captured) throw new Error("Alert receiver did not acknowledge event");
  if (captured.headers.get("authorization") !== "Bearer test-only-secret") throw new Error("Webhook auth header missing");
  const body = await captured.json();
  if (body.environment !== "LOCAL-REHEARSAL" || body.correlation_id !== "run-test-001") throw new Error("Alert identity fields missing");
  if (body.attributes.customer_email || body.attributes.bearer_token || body.attributes.bad_key) throw new Error("Sensitive or unsafe attributes were not filtered");
  if (body.attributes.error_code !== "XX000" || body.attributes.batch_count !== 2) throw new Error("Safe diagnostic attributes were lost");
});

Deno.test("operational alert fails closed for missing or unsafe receiver", async () => {
  const missing = await sendOperationalAlert(base, { url: "" });
  const unsafe = await sendOperationalAlert(base, { url: "http://example.com/alerts" });
  if (missing || unsafe) throw new Error("Unconfigured or non-local insecure receiver was accepted");
});

Deno.test("operational alert reports receiver failure without throwing", async () => {
  const delivered = await sendOperationalAlert(base, {
    url: "http://localhost/alerts",
    fetcher: async () => new Response("unavailable", { status: 503 }),
  });
  if (delivered) throw new Error("A failed receiver was reported as delivered");
});

Deno.test("operational alert aborts a receiver that exceeds the configured timeout", async () => {
  const delivered = await sendOperationalAlert(base, {
    url: "http://localhost/alerts",
    timeoutMs: 5,
    fetcher: (_input, init) => new Promise((_resolve, reject) => {
      const signal = init?.signal;
      if (signal?.aborted) reject(new DOMException("Aborted", "AbortError"));
      else signal?.addEventListener("abort", () => reject(new DOMException("Aborted", "AbortError")), { once: true });
    }),
  });
  if (delivered) throw new Error("A timed-out receiver was reported as delivered");
});
