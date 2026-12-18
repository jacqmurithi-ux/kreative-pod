import { sendOperationalAlert } from "../supabase/functions/_shared/ops-alerts.ts";

const alert = {
  event: "expiry_invocation_failed" as const,
  severity: "critical" as const,
  environment: "LOCAL-REHEARSAL",
  occurred_at: new Date().toISOString(),
  correlation_id: "http-rehearsal-correlation-001",
  summary: "Synthetic expiry worker failure.",
  attributes: {
    error_code: "XX000",
    customer_email: "must-not-arrive@example.test",
    access_token: "must-not-arrive",
  },
};

async function withReceiver(
  handler: (request: Request) => Response | Promise<Response>,
  run: (url: string) => Promise<void>,
) {
  let port = 0;
  const server = Deno.serve({
    hostname: "127.0.0.1",
    port: 0,
    onListen: address => { port = address.port; },
    onError: () => new Response("receiver error", { status: 500 }),
  }, handler);
  try {
    if (!port) throw new Error("Local HTTP receiver did not bind an ephemeral port");
    await run(`http://127.0.0.1:${port}/alerts`);
  } finally {
    await server.shutdown();
  }
}

Deno.test("HTTP alert rehearsal delivers over a real local socket and redacts sensitive fields", async () => {
  let received = 0;
  await withReceiver(async request => {
    received++;
    if (request.headers.get("authorization") !== "Bearer local-only-secret") {
      return new Response("unauthorized", { status: 401 });
    }
    const body = await request.json();
    if (body.attributes.customer_email || body.attributes.access_token) {
      return new Response("sensitive data received", { status: 400 });
    }
    if (body.event !== alert.event || body.correlation_id !== alert.correlation_id) {
      return new Response("identity mismatch", { status: 400 });
    }
    return new Response("accepted", { status: 202 });
  }, async url => {
    const delivered = await sendOperationalAlert(alert, { url, token: "local-only-secret" });
    if (!delivered || received !== 1) throw new Error("Local HTTP receiver did not acknowledge exactly one delivery");
  });
});

Deno.test("HTTP alert receiver deduplicates repeated event identity", async () => {
  const accepted = new Set<string>();
  let requests = 0;
  await withReceiver(async request => {
    requests++;
    const body = await request.json();
    const key = `${body.event}:${body.correlation_id}`;
    accepted.add(key);
    return new Response(JSON.stringify({ accepted: true, duplicate: accepted.size < requests }), {
      status: 202, headers: { "content-type": "application/json" },
    });
  }, async url => {
    const first = await sendOperationalAlert(alert, { url });
    const second = await sendOperationalAlert(alert, { url });
    if (!first || !second || requests !== 2 || accepted.size !== 1) {
      throw new Error("Receiver did not safely collapse duplicate event identities");
    }
  });
});

Deno.test("HTTP alert receiver outage is visible and recovery restores delivery", async () => {
  let unavailable = true;
  let requests = 0;
  await withReceiver(request => {
    requests++;
    return unavailable
      ? new Response("temporarily unavailable", { status: 503 })
      : new Response("accepted", { status: 202 });
  }, async url => {
    const failed = await sendOperationalAlert(alert, { url });
    unavailable = false;
    const recovered = await sendOperationalAlert(alert, { url });
    if (failed || !recovered || requests !== 2) {
      throw new Error("Receiver outage/recovery was not reflected by delivery acknowledgements");
    }
  });
});
