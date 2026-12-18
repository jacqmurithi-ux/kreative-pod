(() => {
  const client = window.KP_SUPABASE;
  const config = window.KP_CONFIG;
  const login = document.getElementById("login");
  const queue = document.getElementById("queue");
  const casesNode = document.getElementById("cases");
  const statusNode = document.getElementById("queue-status");
  const loginStatus = document.getElementById("login-status");
  const roleNode = document.getElementById("role");
  const signout = document.getElementById("signout");
  const refresh = document.getElementById("refresh");
  let accessToken = null;
  let actorRole = null;

  const el = (tag, className, value) => {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (value !== undefined && value !== null) node.textContent = String(value);
    return node;
  };
  const isFinance = () => actorRole === "finance" || actorRole === "superadmin";
  const isOperations = () => actorRole === "operations" || actorRole === "superadmin";
  const money = amount => "KES " + Number(amount || 0).toLocaleString("en-KE");

  async function api(method, body) {
    const response = await fetch(config.url.replace(/\/$/, "") + "/functions/v1/reconciliation", {
      method,
      headers: {
        apikey: config.publishableKey,
        Authorization: "Bearer " + accessToken,
        "Content-Type": "application/json"
      },
      ...(body ? { body: JSON.stringify(body) } : {})
    });
    const result = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(result.error || "Reconciliation request failed");
    return result;
  }

  function actionButton(container, label, action, caseId, noteInput, referenceInput) {
    const button = el("button", "", label);
    button.addEventListener("click", async () => {
      const note = noteInput.value.trim();
      if (note.length < 10) { statusNode.textContent = "Add a clear audit note of at least 10 characters."; noteInput.focus(); return; }
      if (action === "confirm_refund" && !referenceInput.value.trim()) {
        statusNode.textContent = "Enter the Paystack refund reference after independently checking the refund."; referenceInput.focus(); return;
      }
      button.disabled = true;
      statusNode.textContent = "Saving audited action…";
      try {
        await api("POST", {
          case_id: caseId, action, note,
          ...(action === "confirm_refund" ? { provider_refund_reference: referenceInput.value.trim() } : {})
        });
        statusNode.textContent = "Action recorded. Refreshing the reconciliation queue…";
        await loadCases();
      } catch (error) {
        statusNode.textContent = error.message;
        statusNode.className = "status error";
        button.disabled = false;
      }
    });
    container.append(button);
  }

  function renderCase(item) {
    const card = el("article", "case");
    const head = el("div", "case-head");
    const heading = el("div");
    heading.append(el("h2", "", item.case_type.replaceAll("_", " ")));
    heading.append(el("small", "status", "Reference: " + item.provider_reference));
    head.append(heading, el("span", "role", item.status.replaceAll("_", " ")));
    card.append(head);

    const meta = el("div", "case-meta");
    [["Amount", money(item.amount_kes)], ["Currency", item.currency], ["Order ID", item.order_id], ["Created", new Date(item.created_at).toLocaleString("en-KE")]].forEach(([label, value]) => {
      const cell = el("div"); cell.append(el("small", "", label), el("strong", "", value)); meta.append(cell);
    });
    card.append(meta);

    if (item.status === "refund_required") {
      card.append(el("p", "status", "Refund authorised. A finance administrator must execute/check the refund in Paystack, then a different finance administrator records the provider refund reference."));
    }
    if (item.status === "under_review" && item.case_type.startsWith("late_success")) {
      card.append(el("p", "status", "Operations fulfilment approval will recheck current variant stock and consume it atomically. If stock is unavailable, the order remains cancelled."));
    }

    const noteLabel = el("label", "", "Audit / decision note");
    const note = el("textarea");
    note.placeholder = "Record what evidence was checked and why this action is justified…";
    noteLabel.append(note);
    card.append(noteLabel);
    const refLabel = el("label", "", "Paystack refund reference (confirmation only)");
    const ref = el("input");
    ref.placeholder = "RFD-…";
    refLabel.append(ref);
    refLabel.classList.toggle("hidden", !(item.status === "refund_required" && isFinance()));
    card.append(refLabel);

    const buttons = el("div", "buttons");
    if (item.status === "pending" && (isFinance() || isOperations())) {
      actionButton(buttons, "Take for review", "review", item.id, note, ref);
    }
    if (item.status === "under_review" && isFinance()) {
      actionButton(buttons, "Authorise refund", "authorize_refund", item.id, note, ref);
    }
    if (item.status === "under_review" && isOperations()) {
      actionButton(buttons, "Authorise fulfilment", "authorize_fulfilment", item.id, note, ref);
    }
    if (item.status === "refund_required" && isFinance()) {
      actionButton(buttons, "Confirm refund completed", "confirm_refund", item.id, note, ref);
    }
    if (!buttons.childElementCount) buttons.append(el("span", "status", "No action available for your role or this case state."));
    card.append(buttons);

    const details = el("details", "events");
    details.append(el("summary", "", "Audit history (" + (item.events || []).length + ")"));
    (item.events || []).forEach(event => {
      const row = el("div", "event");
      row.append(el("strong", "", event.action.replaceAll("_", " ") + " · " + event.actor_role));
      row.append(el("small", "", event.from_status + " → " + event.to_status + " · " + new Date(event.created_at).toLocaleString("en-KE")));
      row.append(el("div", "", event.note));
      if (event.provider_refund_reference) row.append(el("small", "", "Paystack refund: " + event.provider_refund_reference));
      details.append(row);
    });
    card.append(details);
    return card;
  }

  async function loadCases() {
    statusNode.className = "status";
    statusNode.textContent = "Loading reconciliation cases…";
    casesNode.replaceChildren();
    try {
      const result = await api("GET");
      actorRole = result.actor_role;
      roleNode.textContent = actorRole + " administrator";
      roleNode.classList.remove("hidden");
      signout.classList.remove("hidden");
      refresh.classList.remove("hidden");
      const items = result.cases || [];
      if (!items.length) casesNode.append(el("div", "panel empty", "No payment reconciliation cases."));
      else items.forEach(item => casesNode.append(renderCase(item)));
      statusNode.textContent = items.length + " case(s) · all actions are checked by database permissions and written to the audit trail.";
    } catch (error) {
      statusNode.className = "status error";
      statusNode.textContent = error.message;
      casesNode.replaceChildren();
    }
  }

  async function verifySession() {
    if (!client || !config?.url || !config?.publishableKey) {
      loginStatus.textContent = window.KP_SUPABASE_ERROR || "Development Supabase configuration is unavailable.";
      document.querySelector("#login-form button").disabled = true;
      return;
    }
    const { data } = await client.auth.getSession();
    if (!data.session) { login.classList.remove("hidden"); return; }
    accessToken = data.session.access_token;
    login.classList.add("hidden");
    queue.classList.remove("hidden");
    await loadCases();
  }

  document.getElementById("login-form").addEventListener("submit", async event => {
    event.preventDefault();
    const button = event.currentTarget.querySelector("button");
    button.disabled = true;
    loginStatus.textContent = "Signing in…";
    const { error } = await client.auth.signInWithPassword({
      email: document.getElementById("email").value.trim(),
      password: document.getElementById("password").value
    });
    if (error) {
      loginStatus.textContent = error.message;
      button.disabled = false;
      return;
    }
    const { data } = await client.auth.getSession();
    accessToken = data.session?.access_token || null;
    if (!accessToken) { loginStatus.textContent = "Could not establish administrator session."; button.disabled = false; return; }
    login.classList.add("hidden");
    queue.classList.remove("hidden");
    await loadCases();
    button.disabled = false;
  });

  refresh.addEventListener("click", loadCases);
  signout.addEventListener("click", async () => {
    await client.auth.signOut();
    accessToken = null; actorRole = null;
    queue.classList.add("hidden"); login.classList.remove("hidden");
    roleNode.classList.add("hidden"); signout.classList.add("hidden"); refresh.classList.add("hidden");
    loginStatus.textContent = "Signed out.";
  });

  verifySession();
})();
