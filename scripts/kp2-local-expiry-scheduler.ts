/**
 * Local-only recurring scheduler harness.
 * Refuses non-loopback endpoints and never creates a hosted/production schedule.
 *
 * Required environment:
 *   KP_LOCAL_SUPABASE_URL=http://127.0.0.1:54321
 *   KP_EXPIRY_JOB_SECRET=<local-only secret>
 *   KP_EXPIRY_WATCHDOG_SECRET=<different local-only secret>
 *
 * Optional: KP_LOCAL_SCHEDULER_CYCLES (default 3), KP_LOCAL_SCHEDULER_INTERVAL_MS (default 60000).
 */
const baseUrl = Deno.env.get("KP_LOCAL_SUPABASE_URL") ?? "";
const workerSecret = Deno.env.get("KP_EXPIRY_JOB_SECRET") ?? "";
const watchdogSecret = Deno.env.get("KP_EXPIRY_WATCHDOG_SECRET") ?? "";
const cycles = Number(Deno.env.get("KP_LOCAL_SCHEDULER_CYCLES") ?? "3");
const intervalMs = Number(Deno.env.get("KP_LOCAL_SCHEDULER_INTERVAL_MS") ?? "60000");

let endpoint: URL;
try {
  endpoint = new URL(baseUrl);
} catch {
  throw new Error("KP_LOCAL_SUPABASE_URL must be an explicit local URL");
}
if (!["localhost", "127.0.0.1", "::1"].includes(endpoint.hostname) ||
    !["http:", "https:"].includes(endpoint.protocol) || !workerSecret || !watchdogSecret ||
    workerSecret === watchdogSecret || !Number.isInteger(cycles) || cycles < 1 || cycles > 20 ||
    !Number.isInteger(intervalMs) || intervalMs < 1000 || intervalMs > 3_600_000) {
  throw new Error("Refusing scheduler rehearsal: use loopback Supabase, two distinct local secrets, and bounded cycle settings");
}

const url = baseUrl.replace(/\/$/, "") + "/functions/v1/checkout-expiry";
const wait = (ms: number) => new Promise(resolve => setTimeout(resolve, ms));

async function invoke(mode: "worker" | "watchdog", secret: string, body: Record<string, unknown>) {
  const response = await fetch(url, {
    method: "POST",
    headers: { authorization: `Bearer ${secret}`, "content-type": "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(10_000),
  });
  const result = await response.json().catch(() => ({}));
  const safe = { mode, status: response.status, result };
  console.log(JSON.stringify(safe));
  if (!response.ok) throw new Error(`${mode} invocation failed with HTTP ${response.status}`);
  return result;
}

for (let cycle = 0; cycle < cycles; cycle++) {
  const slot = new Date(Math.floor(Date.now() / 60_000) * 60_000 - cycle * 60_000).toISOString();
  await invoke("worker", workerSecret, { limit: 100, scheduled_for: slot });
  await invoke("watchdog", watchdogSecret, { mode: "watchdog", limit: 100 });
  if (cycle + 1 < cycles) await wait(intervalMs);
}
