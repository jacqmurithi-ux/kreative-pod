import { createClient } from "npm:@supabase/supabase-js@2";
import { handleExpiryRequest } from "../supabase/functions/checkout-expiry/index.ts";

const api = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const workerSecret = Deno.env.get("KP_EXPIRY_JOB_SECRET")!;
const watchdogSecret = Deno.env.get("KP_EXPIRY_WATCHDOG_SECRET")!;
const db = createClient(api, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

function slotAt(offsetMinutes: number) {
  return new Date(Math.floor(Date.now() / 60_000) * 60_000 - offsetMinutes * 60_000).toISOString();
}
async function invoke(mode: "worker" | "watchdog", secret: string, body: Record<string, unknown> = {}) {
  return await handleExpiryRequest(new Request("http://local/functions/v1/checkout-expiry", {
    method: "POST",
    headers: { authorization: `Bearer ${secret}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  }));
}

Deno.test("durable expiry scheduler: three cycles, persisted records, duplicate slots and expired-lease recovery", async () => {
  if (!api || !serviceKey || !workerSecret || !watchdogSecret || workerSecret === watchdogSecret) {
    throw new Error("Local Supabase and two distinct local scheduler secrets are required");
  }

  const slots: string[] = [];
  const observed: Array<{ run_id: string; schedule_slot: string }> = [];
  for (let cycle = 0; cycle < 3; cycle++) {
    const scheduledFor = slotAt(0);
    if (slots.includes(scheduledFor)) throw new Error("Scheduler cycles did not advance to a distinct minute slot");
    slots.push(scheduledFor);
    const response = await invoke("worker", workerSecret, { limit: 100, scheduled_for: scheduledFor });
    const body = await response.json();
    if (response.status !== 200 || !body.run_id || body.schedule_slot !== scheduledFor) {
      throw new Error(`Scheduler cycle failed for ${scheduledFor}: ${JSON.stringify(body)}`);
    }
    const watchdog = await invoke("watchdog", watchdogSecret, { mode: "watchdog", limit: 100 });
    if (watchdog.status !== 200) throw new Error(`Watchdog failed after cycle: ${await watchdog.text()}`);
    observed.push({ run_id: body.run_id, schedule_slot: body.schedule_slot });
    if (cycle < 2) await new Promise((resolve) => setTimeout(resolve, 60_000));
  }

  const { data: persisted, error } = await db.from("kp_expiry_scheduler_runs")
    .select("id,schedule_slot,attempt_no,status,started_at,finished_at,expired_count,backlog_count")
    .in("id", observed.map((r) => r.run_id)).order("schedule_slot");
  if (error) throw error;
  if (persisted?.length !== 3 || persisted.some((r) => r.status !== "succeeded" || r.attempt_no !== 1 || !r.finished_at)) {
    throw new Error(`Three-cycle run records were not durably persisted: ${JSON.stringify(persisted)}`);
  }
  console.log(JSON.stringify({ rehearsal: "three-cycle", persisted_runs: persisted }));

  const duplicate = await invoke("worker", workerSecret, { limit: 100, scheduled_for: slots[2] });
  const duplicateBody = await duplicate.json();
  if (duplicate.status !== 200 || duplicateBody.skipped !== true || duplicateBody.reason !== "already_succeeded") {
    throw new Error(`Duplicate slot was not rejected: ${JSON.stringify(duplicateBody)}`);
  }

  const recoverySlot = slotAt(10);
  const { data: lease, error: leaseError } = await db.rpc("kp_expiry_scheduler_begin", {
    p_schedule_slot: recoverySlot, p_lease_seconds: 120,
  });
  if (leaseError || !lease?.acquired) throw leaseError ?? new Error("Could not create expired-lease fixture");
  const { error: expireLeaseError } = await db.from("kp_expiry_scheduler_runs")
    .update({ lease_until: new Date(Date.now() - 1_000).toISOString() }).eq("id", lease.run_id);
  if (expireLeaseError) throw expireLeaseError;

  const recovered = await invoke("worker", workerSecret, { limit: 100, scheduled_for: recoverySlot });
  const recoveredBody = await recovered.json();
  if (recovered.status !== 200 || !recoveredBody.run_id) {
    throw new Error(`Expired lease was not safely recovered: ${JSON.stringify(recoveredBody)}`);
  }
  const { data: attempts, error: attemptsError } = await db.from("kp_expiry_scheduler_runs")
    .select("attempt_no,status,error_code,finished_at").eq("schedule_slot", recoverySlot).order("attempt_no");
  if (attemptsError) throw attemptsError;
  if (attempts?.length !== 2 || attempts[0].status !== "abandoned" ||
      attempts[0].error_code !== "lease_expired" || attempts[1].attempt_no !== 2 ||
      attempts[1].status !== "succeeded" || !attempts[1].finished_at) {
    throw new Error(`Expired-lease retry history is incorrect: ${JSON.stringify(attempts)}`);
  }
  console.log(JSON.stringify({ rehearsal: "expired-lease-recovery", schedule_slot: recoverySlot, attempts }));
});
