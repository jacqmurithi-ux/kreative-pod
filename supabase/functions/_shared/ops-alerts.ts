export type OperationalSeverity = "critical" | "high";
export type OperationalEvent =
  | "expiry_invocation_failed"
  | "expiry_scheduler_overdue"
  | "expiry_backlog_growing"
  | "late_payment_unresolved"
  | "refund_awaiting_confirmation"
  | "fulfilment_blocked"
  | "alert_delivery_failed";

export interface OperationalAlert {
  event: OperationalEvent;
  severity: OperationalSeverity;
  environment: string;
  occurred_at: string;
  correlation_id: string;
  summary: string;
  attributes?: Record<string, string | number | boolean>;
}

const SAFE_KEY = /^[a-z][a-z0-9_]{0,39}$/;
const SAFE_VALUE = /^[a-zA-Z0-9 ._:/@+-]{1,120}$/;

function sanitizeAttributes(input: OperationalAlert["attributes"] = {}) {
  const output: Record<string, string | number | boolean> = {};
  for (const [key, value] of Object.entries(input).slice(0, 12)) {
    if (!SAFE_KEY.test(key) || /(email|phone|token|secret|password|authorization|payload|card|customer|personal)/i.test(key)) continue;
    if (typeof value === "string" && SAFE_VALUE.test(value)) output[key] = value;
    else if (typeof value === "number" && Number.isFinite(value)) output[key] = value;
    else if (typeof value === "boolean") output[key] = value;
  }
  return output;
}

/** Sends a redacted operational event to a configured server-side webhook.
 * Returns false when unconfigured, unavailable or rejected; it never throws.
 */
export async function sendOperationalAlert(
  alert: OperationalAlert,
  options: { url?: string; token?: string; fetcher?: typeof fetch; timeoutMs?: number } = {},
): Promise<boolean> {
  const url = options.url ?? Deno.env.get("KP_ALERT_WEBHOOK_URL") ?? "";
  if (!url) return false;
  let target: URL;
  try {
    target = new URL(url);
    if (target.protocol !== "https:" && target.hostname !== "127.0.0.1" && target.hostname !== "localhost") return false;
  } catch {
    return false;
  }
  const token = options.token ?? Deno.env.get("KP_ALERT_WEBHOOK_SECRET") ?? "";
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), options.timeoutMs ?? 2000);
  try {
    const response = await (options.fetcher ?? fetch)(target, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        ...(token ? { authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify({
        event: alert.event,
        severity: alert.severity,
        environment: alert.environment,
        occurred_at: alert.occurred_at,
        correlation_id: alert.correlation_id,
        summary: alert.summary.slice(0, 200),
        attributes: sanitizeAttributes(alert.attributes),
      }),
      signal: controller.signal,
    });
    return response.ok;
  } catch {
    return false;
  } finally {
    clearTimeout(timeout);
  }
}
