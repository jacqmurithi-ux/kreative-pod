# KREATIVE POD 2.0 — isolated deployment-readiness rehearsal

**Status:** preparation/runbook only. Not deployed.  
**Release boundary:** PR #10 remains Draft; production Supabase and the existing Timau Union FC shop remain untouched; live checkout remains disabled; refunds remain manual in Paystack.

## 1. Rehearsal boundary and environment

Use only the local Supabase stack created by the repository CI workflow, or a separately approved disposable Supabase test project. This runbook does not authorise creating a billable Supabase branch/project, deploying Edge Functions, setting project secrets, configuring a hosted scheduler, connecting a real Paystack account, or changing production.

Required isolation controls:

- Use synthetic customers, creators, products, variants and orders. Never copy production customer/payment data.
- Use Paystack test-mode credentials only. Do not use live `sk_live_` or live webhook secrets.
- Keep `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_SECRET_KEY`, `KP_EXPIRY_JOB_SECRET`, and Paystack secrets out of Git, browser code, CI logs and screenshots.
- Use a dedicated test alert receiver (local stub or test mailbox). Never route rehearsal alerts to a real customer.
- Confirm the Supabase API URL and Paystack API base URL point to the isolated test services before every run.
- Record the environment identifier, commit SHA, start/end time and operator. Redact credentials and personal data from evidence.

**Stop immediately** if an environment identifier or endpoint cannot be positively identified as isolated.

## 2. Entry checks

- [ ] PR #10 is still open and Draft; record its head SHA.
- [ ] CI local-stack workflow is green for that exact SHA.
- [ ] Local PostgreSQL 17 migration and assertions complete without skipped/error steps.
- [ ] Checkout, expiry and reconciliation Edge Function type checks pass.
- [ ] Test dataset contains at least one unpaid expiring checkout, one successful payment, one late-success reconciliation case and one cancelled order with enough/insufficient stock fixtures.
- [ ] Test Paystack account is in test mode; verify this in the Paystack dashboard before any test transaction.
- [ ] Test alert sink is reachable and records message IDs/timestamps.
- [ ] No production project URL, production service key, live Paystack key or production webhook URL is present in the rehearsal environment.

## 3. Trusted expiry scheduler rehearsal

The expiry endpoint is `POST /functions/v1/checkout-expiry`. Worker invocations require the exact bearer token configured as `KP_EXPIRY_JOB_SECRET`; watchdog invocations use a separate `KP_EXPIRY_WATCHDOG_SECRET`. Both reject missing/incorrect credentials and limit each batch to 1–1000 attempts (default 100). The worker persists schedule-slot leases and attempt history in `kp_expiry_scheduler_runs`; the same successful minute slot cannot be processed twice. Failed runs record bounded exponential retry time, and expired leases can be reclaimed. The watchdog uses a persisted activation baseline and the expected interval to detect overdue scheduler activity.

For the rehearsal, use a local scheduler harness or a manually triggered test runner that behaves like a recurring scheduler. Do not configure a production cron job. Set the next run interval to one minute for the test, and log scheduled time, actual start/end, HTTP status, response `expired_count`, duration and correlation/run ID.

Example request (replace only with local/test values; never paste a secret into a shell history or commit it):

```sh
curl --fail-with-body --silent --show-error \
  -X POST "$TEST_SUPABASE_URL/functions/v1/checkout-expiry" \
  -H "Authorization: Bearer $KP_EXPIRY_JOB_SECRET" \
  -H "Content-Type: application/json" \
  --data '{"limit":100}'
```

Expected checks:

1. No/incorrect bearer token returns 401 and expires nothing.
2. Correct token returns 200 with an integer `expired_count` and the requested batch limit.
3. An eligible unpaid attempt expires, its parent and creator orders are cancelled, and each reserved variant quantity is released exactly once.
4. A second invocation is safe and does not release the same reservation again.
5. More than one concurrent worker does not double-process the same attempt (`SKIP LOCKED`).
6. An injected database/RPC failure returns 500; the scheduler marks the run failed and retries on the next interval without treating it as success.
7. A Paystack success arriving after expiry creates one reconciliation case; it does not reopen the cancelled order or consume released stock.

A one-minute cadence is the proposed operational target, not proof of a configured scheduler. A loopback-only harness is available at `scripts/kp2-local-expiry-scheduler.ts`. Start the local Supabase stack and serve the expiry Edge Function with local-only environment values, then run the harness with `KP_LOCAL_SUPABASE_URL=http://127.0.0.1:54321`, distinct `KP_EXPIRY_JOB_SECRET` and `KP_EXPIRY_WATCHDOG_SECRET`, `KP_LOCAL_SCHEDULER_CYCLES=3`, and `KP_LOCAL_SCHEDULER_INTERVAL_MS=60000`. The harness refuses non-loopback endpoints and does not configure cron. The migration creates durable run/config/outbox tables and service-role-only RPCs; CI assertions exercise lease exclusion, successful-slot idempotency, failure backoff, outbox deduplication, retry and acknowledgement. Do not claim operational scheduler readiness until the local harness has completed multiple cycles and a separate watchdog schedule has demonstrated overdue detection. Production requires an independently operated watchdog trigger; a scheduler cannot reliably report its own total outage.

## 4. Operational alerting rehearsal

**Implementation status:** a server-side webhook adapter exists at `supabase/functions/_shared/ops-alerts.ts`. Operational alerts are persisted in `kp_ops_alert_outbox` with stable dedupe keys, leases, retry timestamps, exponential backoff and a dead-letter state. The expiry worker and watchdog enqueue redacted invocation-failure, overdue-scheduler, growing-backlog and exhausted-alert-delivery events. The Edge Function claims and dispatches queued events, then records acknowledgement or schedules retry. CI tests the adapter against a real local HTTP receiver and separately tests outbox deduplication, retry and acknowledgement in PostgreSQL. This is still local evidence, not proof of a deployed receiver, durable external acknowledgement, named ownership or production escalation.

Before an isolated deployment rehearsal can pass, configure the adapter against a dedicated test receiver and prove actual delivery and acknowledgement. Set `KP_ALERT_WEBHOOK_URL`, `KP_ALERT_WEBHOOK_SECRET` and `KP_ENVIRONMENT` only in the isolated test environment. The adapter must not expose secrets or customer data. The expiry worker enqueues `expiry_invocation_failed` when its expiry RPC fails. The shared `kp_expiry_check_health` database routine also enqueues `expiry_scheduler_overdue`, `expiry_backlog_growing`, and `alert_delivery_failed` when their persisted health thresholds are crossed; CI exercises overdue detection, while the local HTTP receiver rehearsal verifies outbox delivery failure and recovery. The `late_payment_unresolved`, `refund_awaiting_confirmation`, and `fulfilment_blocked` events are now emitted by the reconciliation and fulfilment application flows. The migration installs insert/update triggers for unresolved late-payment and refund-authorised cases; the reconciliation Edge Function queues a fulfilment-blocked alert when inventory recovery fails. The current PR head's local Supabase integration test asserts each dedupe key, event type, high severity and pending outbox state (including the `inventory_unavailable` reason). This closes the implementation and local integration-test gap only; it does not prove external alert delivery, named ownership, SLA escalation or production operation.

| Alert | Trigger | Severity | Required evidence |
|---|---|---|---|
| Expiry invocation failed | Non-2xx response, timeout, or RPC error | Critical | Run ID, timestamp, HTTP status/error class, retry result |
| Expiry scheduler overdue | No successful run within 3 expected intervals | High | Last success, expected/actual time, missed interval count |
| Expiry backlog growing | Eligible attempts remain beyond 3 intervals or batch limit repeatedly reached | High | Count and oldest eligible age; no customer details |
| Late payment unresolved | Reconciliation case remains pending beyond agreed operating SLA | High | Case ID, age, case type; restricted to authorised staff |
| Refund awaiting confirmation | Refund authorised but no independently verified Paystack refund reference recorded within SLA | High | Case ID, age and assigned finance role |
| Fulfilment blocked | Approved recovery cannot reserve required stock | High | Case ID and variant identifiers restricted to operations |
| Alert delivery failed | Test/production alert adapter cannot deliver or acknowledge | Critical | Adapter error, retry count and dead-letter/reference ID |

Alert handling requirements:

- Deduplicate repeated alerts by stable event key; update the existing incident rather than flooding operators.
- Include environment label (`LOCAL-REHEARSAL` or approved test project), severity, event time, run/case ID and a safe diagnostic.
- Never include bearer tokens, service-role keys, Paystack secrets, full customer email, payment-card data or unredacted webhook payloads.
- Critical alerts page the designated on-call owner immediately; high alerts create an assigned operations/finance task. Define named owners and response SLAs before the test; do not invent them in code.
- Record delivery, acknowledgement, resolution and escalation timestamps.
- Test success, failure, duplicate delivery, receiver outage, retry and recovery. An alert that only appears in a local console is not a verified operational alert.

## 5. Refund procedure — Paystack test mode only

Refunds are not automated by this branch. Rehearse only against a test-mode transaction created by the isolated rehearsal.

1. Finance reviewer signs in and takes the reconciliation case.
2. A different finance administrator authorises the refund.
3. The authorised operator executes the refund manually in the Paystack test dashboard and independently verifies the provider result.
4. A third, distinct finance administrator confirms completion in the reconciliation console using the actual unique Paystack refund reference.
5. Verify the reconciliation event history is append-only and records each actor/action.
6. Verify the payment attempt is `reversed`, the parent order and every creator order are `refunded`, and the case reaches its expected terminal state.
7. Repeat the confirmation request and verify it cannot create a second refund confirmation or duplicate financial transition.
8. Test wrong role, same-person approval/confirmation, missing reference, reused reference and provider refund failure; all must be rejected or remain unresolved without falsely marking the order refunded.

Never use a live Paystack transaction for this rehearsal. Never mark a refund complete based only on an authorisation or an operator's assertion.

## 6. Fulfilment recovery procedure

Use a synthetic late-success case whose order remains cancelled and whose reserved stock has already been released.

1. Operations reviewer takes the case.
2. A different operations administrator approves recovery.
3. The database rechecks and locks all required variant inventory in stable order.
4. With sufficient stock, verify inventory is consumed atomically and parent/creator orders are restored to the paid state for fulfilment.
5. With insufficient stock, verify the transaction rolls back completely: no stock changes, no order reopening and no successful resolution event.
6. Verify the audit trail records distinct actors and immutable transition events.
7. Confirm that authorising recovery does not mark the goods packed, dispatched or delivered; normal fulfilment evidence is still required.

## 7. Evidence package and pass criteria

Capture a single evidence bundle containing:

- [ ] PR number, exact head SHA and CI run URL/results.
- [ ] Test environment identity and redacted configuration checklist.
- [ ] Scheduler run history with at least two successful scheduled invocations.
- [ ] Authentication rejection, worker error, retry, duplicate and concurrent-run results.
- [ ] Expired attempt/order/reservation before-and-after assertions.
- [ ] Alert delivery, deduplication, acknowledgement, receiver-outage and recovery evidence.
- [x] Local integration assertions for `late_payment_unresolved`, `refund_awaiting_confirmation` and `fulfilment_blocked` outbox records on the recorded PR head; retain the CI run URL and exact SHA.
- [ ] Paystack test transaction reference, test refund reference and reconciled database states (redact customer data).
- [ ] Fulfilment sufficient-stock and insufficient-stock results.
- [ ] Audit event read-back and role-separation evidence.
- [ ] Outstanding defects, owner and remediation decision.

The rehearsal passes only when every applicable item is observed and independently read back. A committed runbook, configured secret, green unit test, mocked provider response or manually invoked endpoint alone is not a pass.

## 8. Explicit release blockers

Until separately approved and evidenced:

- No production migration, Edge Function deployment, secret change, scheduler configuration, DNS change or checkout enablement.
- No production Paystack keys, real transactions or refunds.
- No merging PR #10 or changing its Draft status.
- No migration of or cutover from the existing Timau Union FC shop.
- No claim of production readiness.

**Decision:** preparation only. Deployment readiness remains **NOT YET VERIFIED** pending an isolated deployed rehearsal and alert-delivery implementation.
