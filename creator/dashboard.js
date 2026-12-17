(() => {
  const $ = (selector) => document.querySelector(selector);
  const navItems = document.querySelectorAll(".nav-item");
  const panels = document.querySelectorAll(".view-panel");
  const titles = {
    overview: ["Good to have you here.", "Your business at a glance. Track orders, understand your earnings and keep growing."],
    sales: ["Sales & earnings", "Understand what you have sold and how each transaction contributes to your earnings."],
    payouts: ["Your payouts", "Follow your 15th and month-end payout projections, approvals and payment history."],
    orders: ["Orders & fulfilment", "Manage your assigned products from payment confirmation through delivery or collection."],
    products: ["Products & inventory", "Manage your listings, stock levels and product approval status."],
    performance: ["Your performance", "Understand product discovery, sales trends and customer activity."]
  };
  const statusEl = $("#workspace-status");
  const authPanel = $("#creator-auth-panel");
  const authMessage = $("#creator-auth-message");
  const productList = $("#creator-products-list");
  const signOutButton = $("#creator-signout");
  const authClient = window.KP_SUPABASE;
  const apiUrl = window.KP_MARKETPLACE_API;

  const escapeHtml = (value) => String(value ?? "").replace(/[&<>"']/g, (c) => ({
    "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#39;"
  }[c]));
  const money = (value) => new Intl.NumberFormat("en-KE", {
    style:"currency", currency:"KES", maximumFractionDigits:0
  }).format(Number(value || 0));

  function setStatus(label, message, state = "info") {
    if (!statusEl) return;
    statusEl.dataset.state = state;
    statusEl.innerHTML = "<span>" + escapeHtml(label) + "</span> " + escapeHtml(message);
  }
  function showView(view) {
    if (!titles[view]) return;
    navItems.forEach(button => button.classList.toggle("active", button.dataset.view === view));
    panels.forEach(panel => panel.classList.toggle("active", panel.id === "view-" + view));
    $("#currentCrumb").textContent = view === "overview" ? "Overview" : titles[view][0];
    $("#pageTitle").textContent = titles[view][0];
    $("#pageSubtitle").textContent = titles[view][1];
    $("#sidebar").classList.remove("open");
    window.scrollTo({top:0,behavior:"smooth"});
  }
  navItems.forEach(button => button.addEventListener("click", () => showView(button.dataset.view)));
  document.querySelectorAll("[data-go]").forEach(button => button.addEventListener("click", () => showView(button.dataset.go)));
  $("#mobileMenu").addEventListener("click", () => $("#sidebar").classList.toggle("open"));

  function renderProducts(products, creators, inventory = []) {
    const inventoryByProduct = new Map(inventory.map(item => [item.product_id,item]));
    const creatorById = new Map(creators.map(c => [c.id,c]));
    if (!products.length) {
      productList.innerHTML = '<div class="empty-state"><span class="empty-icon">◇</span><strong>No products found yet</strong><p>Products attached to your creator account will appear here.</p></div>';
      return;
    }
    productList.innerHTML = products.map(product => {
      const creator = creatorById.get(product.creator_id);
      const published = product.status === "published";
      return '<article class="creator-product-card">' +
        '<div class="creator-product-main"><span class="creator-product-status ' + (published ? "is-published" : "") + '">' + escapeHtml(String(product.status || "unknown").replaceAll("_"," ")) + '</span>' +
        '<h3>' + escapeHtml(product.title) + '</h3><p>' + escapeHtml(creator?.display_name || "Your creator profile") +
        (product.condition ? " · " + escapeHtml(product.condition.replaceAll("_"," ")) : "") + '</p></div>' +
        '<strong class="creator-product-price">' + money(product.price_kes) + '</strong>' +
        '<p class="creator-product-stock">' + (inventoryByProduct.has(product.id)
          ? 'Available stock: ' + Math.max(0,Number(inventoryByProduct.get(product.id).quantity_on_hand)-Number(inventoryByProduct.get(product.id).quantity_reserved))
          : 'Stock record unavailable') + '</p>' +
        (published ? '<button class="primary-button creator-share-button" type="button" data-share-product="' + escapeHtml(product.id) + '">Create share link</button>' :
        '<span class="creator-share-unavailable">Share available after publication</span>') +
        '</article>';
    }).join("");
    productList.querySelectorAll("[data-share-product]").forEach(button => {
      button.addEventListener("click", () => createShareLink(button.dataset.shareProduct, button));
    });
  }

  const formatDate = (value) => value ? new Intl.DateTimeFormat("en-KE", {
    dateStyle:"medium", timeStyle:"short", timeZone:"Africa/Nairobi"
  }).format(new Date(value)) : "—";

  async function completeProduction(creatorOrderId, button) {
    if (!authClient || !apiUrl || !window.confirm("Confirm that production is complete and this order is ready for dispatch or collection?")) return;
    const {data:{session}} = await authClient.auth.getSession();
    if (!session?.access_token) {
      setStatus("SESSION EXPIRED", "Sign in again before updating fulfilment.", "warning");
      authPanel.hidden = false;
      return;
    }
    button.disabled = true;
    button.textContent = "Updating…";
    try {
      const response = await fetch(apiUrl, {
        method:"POST",
        headers:{
          "Content-Type":"application/json",
          "apikey":authClient.supabaseKey,
          "Authorization":"Bearer " + session.access_token
        },
        body:JSON.stringify({
          action:"creator_production_complete",
          creator_order_id:creatorOrderId,
          reason:"Creator confirmed production complete and ready for dispatch or collection."
        })
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(result.error || "The order could not be updated.");
      setStatus("ORDER READY", "Production completion was recorded. Eligible earnings were evaluated against payment and active holds.", "success");
      await refreshSession();
    } catch (error) {
      button.disabled = false;
      button.textContent = "Mark production complete";
      setStatus("UPDATE NOT COMPLETED", error.message || "Please retry.", "error");
    }
  }

  function renderCreatorWorkspace(creators) {
    const financialCreators = creators.filter(c => c.financial_access);
    const financialAccess = financialCreators.length > 0;
    const flat = (source,key) => source.flatMap(c => Array.isArray(c[key]) ? c[key] : []);
    const sum = (source,fn) => source.reduce((total,c) => total + Number(fn(c) || 0),0);
    const paidSales = sum(financialCreators,c => c.overview?.paid_sales_kes);
    const available = sum(financialCreators,c => c.earnings?.available_kes);
    const pending = sum(financialCreators,c => c.earnings?.pending_kes);
    const allocated = sum(financialCreators,c => c.earnings?.allocated_kes);
    const paidOut = sum(financialCreators,c => c.earnings?.paid_kes);
    const net = pending + available + allocated + paidOut;
    const units = sum(financialCreators,c => c.overview?.units_sold);
    const outstanding = sum(creators,c => c.overview?.orders_to_fulfil);
    const sales = flat(financialCreators,"sales");
    const orders = flat(creators,"orders");
    const payouts = flat(financialCreators,"payouts");
    const performance = flat(financialCreators,"performance");

    $("#overview-sales").textContent = financialAccess ? money(paidSales) : "Restricted";
    $("#overview-net").textContent = financialAccess ? money(net) : "Restricted";
    $("#overview-available").textContent = financialAccess ? money(available) : "Restricted";
    $("#overview-orders").textContent = String(outstanding);
    $("#sales-gross").textContent = financialAccess ? money(paidSales) : "Restricted";
    $("#sales-net").textContent = financialAccess ? money(net) : "Restricted";
    $("#sales-units").textContent = financialAccess ? String(units) : "Restricted";
    $("#payout-available").textContent = financialAccess ? money(available) : "Restricted";
    $("#payout-next").textContent = financialAccess ? money(available) : "Restricted";
    $("#payout-paid").textContent = financialAccess ? money(paidOut) : "Restricted";

    const salesTable = $("#sales-table");
    salesTable.innerHTML = !financialAccess
      ? '<tr><td colspan="6" class="table-empty">Sales and earnings are restricted to creator owners and managers.</td></tr>'
      : sales.length ? sales.map(sale => {
      const entries = Array.isArray(sale.ledger_entries) ? sale.ledger_entries : [];
      const netAmount = entries.reduce((n,e) => n + Number(e.amount_kes || 0),0);
      const netLabel = entries.length ? money(netAmount) : "Not posted";
      return '<tr><td>' + escapeHtml(sale.order_number || "Order") + '<small>' +
        escapeHtml(formatDate(sale.created_at)) + '</small></td><td>' +
        escapeHtml(sale.title || "Product") + '<small>Qty ' + escapeHtml(sale.quantity) +
        '</small></td><td>' + money(sale.gross_kes) + '</td><td>' +
        money(sale.commission_kes) + '</td><td>' + netLabel + '</td><td>' +
        escapeHtml(sale.payment_state || "verified") + '</td></tr>';
    }).join("") : '<tr><td colspan="6" class="table-empty">No verified paid sales are recorded for your creator account yet.</td></tr>';

    const orderMarkup = orders.length ? orders.map(order =>
      '<article class="calendar-row"><div class="calendar-date"><b>↗</b><small>' +
      escapeHtml(String(order.status || "new").replaceAll("_"," ").toUpperCase()) +
      '</small></div><div><strong>' + escapeHtml(order.order_number || "Marketplace order") +
      '</strong><p>' + escapeHtml(formatDate(order.created_at)) + ' · ' +
      (order.items || []).map(item => escapeHtml(item.title) + ' × ' + escapeHtml(item.quantity)).join(", ") +
      '</p><small>' + escapeHtml((order.timeline || []).map(e => String(e.event || "").replaceAll("_"," ")).join(" · ") || "No fulfilment events recorded") +
      '</small>' + (order.status === "processing"
        ? '<button class="primary-button" type="button" data-ready-order="' + escapeHtml(order.creator_order_id) + '">Mark production complete</button>'
        : '') + '</div></article>'
    ).join("") : '<div class="empty-state"><span class="empty-icon">▤</span><strong>No creator orders yet</strong><p>There are no order records assigned to your active creator membership.</p></div>';
    $("#orders-list").innerHTML = orderMarkup;
    const bindReadyButtons = (container) => container.querySelectorAll("[data-ready-order]").forEach(button =>
      button.addEventListener("click", () => completeProduction(button.dataset.readyOrder, button))
    );
    bindReadyButtons($("#orders-list"));
    $("#overview-queue").innerHTML = orders.length
      ? orderMarkup
      : '<div class="empty-state"><span class="empty-icon">▤</span><strong>No orders need attention</strong><p>There are no creator orders assigned to your account.</p></div>';
    bindReadyButtons($("#overview-queue"));

    const payoutHistory = $("#payout-history");
    payoutHistory.innerHTML = !financialAccess
      ? '<div class="empty-state compact"><strong>Payout details restricted</strong><p>Only creator owners and managers can view financial and payout records.</p></div>'
      : payouts.length ? payouts.map(p =>
      '<div class="calendar-row"><div class="calendar-date"><b>' +
      escapeHtml(new Date(p.payout_date + "T12:00:00+03:00").toLocaleDateString("en-KE",{day:"2-digit",timeZone:"Africa/Nairobi"})) +
      '</b><small>' + escapeHtml(p.batch_state || "recorded") +
      '</small></div><div><strong>' + money(p.amount_kes) +
      '</strong><p>Payout cycle · ' + escapeHtml(formatDate(p.cutoff_at)) + '</p></div></div>'
    ).join("") : '<div class="empty-state compact"><span class="empty-icon">⇄</span><strong>No payout records to show</strong><p>There are no payout allocations recorded for your creator account.</p></div>';

    const views = performance.reduce((n,p) => n + Number(p.views_30d || 0),0);
    const attributed = performance.reduce((n,p) => n + Number(p.attributed_orders_30d || 0),0);
    $("#perf-views").textContent = financialAccess ? String(views) : "Restricted";
    $("#perf-conversion").textContent = financialAccess ? (views ? (attributed / views * 100).toFixed(1) + "%" : "—") : "Restricted";
    $("#perf-repeat").textContent = financialAccess ? "Not measured" : "Restricted";
    $("#performance-list").innerHTML = !financialAccess
      ? '<div class="empty-state"><strong>Performance data restricted</strong><p>Only creator owners and managers can view performance analytics.</p></div>'
      : performance.length
      ? performance.sort((a,b) => Number(b.orders_30d || 0)-Number(a.orders_30d || 0)).map(p =>
        '<div class="calendar-row"><div class="calendar-date"><b>⌁</b><small>30 DAYS</small></div><div><strong>' +
        escapeHtml(p.title) + '</strong><p>' + escapeHtml(p.views_30d) + ' engaged visitors · ' +
        escapeHtml(p.orders_30d) + ' verified orders · ' + escapeHtml(p.units_30d) + ' units sold</p></div></div>'
      ).join("")
      : '<div class="empty-state"><span class="empty-icon">⌁</span><strong>No discovery activity yet</strong><p>Performance metrics will appear when real product engagement and verified sales are recorded.</p></div>';

    const ownProducts = creators.flatMap(c => c.products || []);
    $("#products-published").textContent = String(ownProducts.filter(p => p.status === "published").length);
    $("#products-review").textContent = String(ownProducts.filter(p => p.status === "pending_review").length);
    $("#products-low-stock").textContent = "Not configured";
    $("#overview-catalogue").innerHTML = ownProducts.length
      ? '<div class="creator-products">' + ownProducts.slice(0,4).map(p =>
        '<p><strong>' + escapeHtml(p.title) + '</strong> · ' + money(p.price_kes) + '</p>'
      ).join("") + '</div>'
      : '<div class="empty-state compact"><strong>No products yet</strong><p>Your approved products will appear in the shared marketplace.</p></div>';
  }

  async function loadCreatorProducts(user) {
    if (!authClient) {
      setStatus("UNAVAILABLE", window.KP_SUPABASE_ERROR || "Secure account service is unavailable.", "error");
      return;
    }
    setStatus("SIGNED IN", "Checking your creator membership…", "info");
    const {data: memberships, error: membershipError} = await authClient
      .from("kp_creator_members")
      .select("creator_id,membership_role,status")
      .eq("user_id", user.id)
      .eq("status", "active");
    if (membershipError) {
      setStatus("SETUP PENDING", "Your account is signed in, but creator workspace data is not available yet. The marketplace database has not been deployed to production.", "warning");
      productList.innerHTML = '<div class="empty-state"><span class="empty-icon">◷</span><strong>Creator workspace setup is pending</strong><p>Your sign-in worked. Product access will activate after the approved marketplace database release.</p></div>';
      return;
    }
    const creatorIds = [...new Set((memberships || []).map(m => m.creator_id))];
    if (!creatorIds.length) {
      setStatus("NO CREATOR ACCESS", "This account has no active KREATIVE POD creator membership.", "warning");
      productList.innerHTML = '<div class="empty-state"><span class="empty-icon">◇</span><strong>No active creator profile</strong><p>Creator access is granted through an approved marketplace membership. Club roles do not automatically grant creator access.</p></div>';
      return;
    }
    const [{data:creators,error:creatorError},{data:products,error:productError},{data:workspaceResult,error:workspaceError}] = await Promise.all([
      authClient.from("kp_creators").select("id,slug,display_name,status").in("id",creatorIds),
      authClient.from("kp_products").select("id,creator_id,slug,title,price_kes,status,condition,created_at").in("creator_id",creatorIds).order("created_at",{ascending:false}).limit(100),
      authClient.rpc("kp_get_creator_workspace")
    ]);
    if (creatorError || productError || workspaceError) {
      setStatus("WORKSPACE DATA UNAVAILABLE", "Your sign-in is valid, but the approved creator workspace data service is not available. No financial figures are being estimated or invented.", "error");
      return;
    }
    const activeCreators = (creators || []).filter(c => c.status === "active");
    const activeIds = new Set(activeCreators.map(c => c.id));
    const ownProducts = (products || []).filter(p => activeIds.has(p.creator_id));
    const productIds = ownProducts.map(p => p.id);
    // Production inventory is variant-scoped. Never query or create the obsolete
    // product-level kp_inventory relation. Aggregate allocated variant stock only
    // for the product summary shown in this dashboard.
    let inventory = [];
    if (productIds.length) {
      const {data:variantRows,error:variantError} = await authClient
        .from("kp_product_variants")
        .select("id,product_id,attributes")
        .in("product_id",productIds);
      if (!variantError && (variantRows || []).length) {
        const variantIds = variantRows.map(variant => variant.id);
        const {data:inventoryRows,error:inventoryError} = await authClient
          .from("kp_variant_inventory")
          .select("variant_id,quantity_on_hand,quantity_reserved")
          .in("variant_id",variantIds);
        if (!inventoryError) {
          const inventoryByVariant = new Map((inventoryRows || []).map(row => [row.variant_id,row]));
          const totalsByProduct = new Map();
          variantRows.forEach(variant => {
            // Legacy stock is deliberately withheld until it is allocated to a
            // concrete variant; do not expose it as sellable product stock.
            if (variant.attributes?.legacy_stock_unallocated === true) return;
            const stock = inventoryByVariant.get(variant.id);
            if (!stock) return;
            const total = totalsByProduct.get(variant.product_id) || {
              product_id:variant.product_id,quantity_on_hand:0,quantity_reserved:0
            };
            total.quantity_on_hand += Number(stock.quantity_on_hand || 0);
            total.quantity_reserved += Number(stock.quantity_reserved || 0);
            totalsByProduct.set(variant.product_id,total);
          });
          inventory = [...totalsByProduct.values()];
        }
      }
    }
    const workspaceCreators = (workspaceResult?.creators || []).filter(c => activeIds.has(c.creator_id));
    const productsByCreator = new Map(activeCreators.map(c => [c.id,[]]));
    ownProducts.forEach(p => productsByCreator.get(p.creator_id)?.push(p));
    workspaceCreators.forEach(c => { c.products = productsByCreator.get(c.creator_id) || []; });
    $("#creator-profile-name").textContent = activeCreators.length === 1 ? activeCreators[0].display_name : activeCreators.length + " creator profiles";
    $("#creator-profile-state").textContent = "Authenticated creator";
    $("#creator-avatar").textContent = (activeCreators[0]?.display_name || "KP").slice(0,2).toUpperCase();
    setStatus("CONNECTED", "Authenticated creator workspace loaded from verified marketplace records. Financial and order data is scoped to your active creator memberships.", "success");
    signOutButton.hidden = false;
    renderProducts(ownProducts, activeCreators, inventory);
    renderCreatorWorkspace(workspaceCreators);
  }

  async function refreshSession() {
    if (!authClient) {
      setStatus("UNAVAILABLE", window.KP_SUPABASE_ERROR || "Secure account service is unavailable.", "error");
      authPanel.hidden = false;
      return;
    }
    const {data,error} = await authClient.auth.getSession();
    if (error) {
      setStatus("SESSION ERROR", "We could not verify your session. Please sign in again.", "error");
      authPanel.hidden = false;
      return;
    }
    if (!data.session) {
      authPanel.hidden = false;
      signOutButton.hidden = true;
      $("#creator-profile-name").textContent = "Creator account";
      $("#creator-profile-state").textContent = "Not signed in";
      setStatus("SIGN IN REQUIRED", "Sign in with the email already registered to your creator account.", "warning");
      return;
    }
    authPanel.hidden = true;
    $("#creator-profile-name").textContent = data.session.user.email || "Creator account";
    $("#creator-profile-state").textContent = "Checking access…";
    await loadCreatorProducts(data.session.user);
  }

  $("#creator-signin-form").addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!authClient) return;
    const email = $("#creator-email").value.trim();
    authMessage.textContent = "Sending your secure sign-in link…";
    const {error} = await authClient.auth.signInWithOtp({
      email,
      options: { shouldCreateUser:false, emailRedirectTo:window.location.href.split("#")[0] }
    });
    authMessage.textContent = error
      ? "Sign-in link could not be sent: " + error.message
      : "Check your email for a secure sign-in link. Return here after opening it.";
  });

  signOutButton.addEventListener("click", async () => {
    if (!authClient) return;
    const {error} = await authClient.auth.signOut();
    if (error) setStatus("SIGN OUT ERROR", "Your session could not be closed. Please retry.", "error");
    else {
      authPanel.hidden = false;
      signOutButton.hidden = true;
      productList.innerHTML = "";
      await refreshSession();
    }
  });

  async function createShareLink(productId, button) {
    if (!authClient || !apiUrl) return;
    const {data:{session}} = await authClient.auth.getSession();
    if (!session?.access_token) {
      setStatus("SESSION EXPIRED", "Sign in again before creating a product link.", "warning");
      authPanel.hidden = false;
      return;
    }
    button.disabled = true;
    button.textContent = "Creating…";
    try {
      const response = await fetch(apiUrl, {
        method:"POST",
        headers:{
          "Content-Type":"application/json",
          "apikey":authClient.supabaseKey,
          "Authorization":"Bearer " + session.access_token
        },
        body:JSON.stringify({action:"share_create",product_id:productId})
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok || !result.share_token) {
        if (response.status === 401) {
          setStatus("SESSION EXPIRED", "Sign in again before creating a product link.", "warning");
          authPanel.hidden = false;
        }
        throw new Error(result.error || "A share link could not be created.");
      }
      const shareUrl = new URL("/index.html",window.location.origin);
      shareUrl.searchParams.set("ref",result.share_token);
      shareUrl.hash = "shop";
      const url = shareUrl.toString();
      const controls = document.createElement("div");
      controls.className = "creator-share-controls";
      const copyButton = document.createElement("button");
      copyButton.type = "button";
      copyButton.textContent = "Copy link";
      copyButton.addEventListener("click", async () => {
        try {
          if (navigator.clipboard?.writeText) await navigator.clipboard.writeText(url);
          else window.prompt("Copy your product link", url);
          copyButton.textContent = "Copied ✓";
        } catch {
          window.prompt("Copy your product link", url);
        }
      });
      const shareButton = document.createElement("button");
      shareButton.type = "button";
      shareButton.textContent = "Share ↗";
      shareButton.addEventListener("click", async () => {
        const productTitle = button.closest(".creator-product-card")?.querySelector("h3")?.textContent || "my product";
        if (!navigator.share) {
          try {
            if (navigator.clipboard?.writeText) await navigator.clipboard.writeText(url);
            else window.prompt("Copy your product link", url);
            shareButton.textContent = "Copied ✓";
          } catch { window.prompt("Copy your product link", url); }
          return;
        }
        try {
          await navigator.share({title:productTitle,text:"Discover " + productTitle + " on KREATIVE POD — Union for Creators.",url});
          shareButton.textContent = "Shared ✓";
        } catch (shareError) {
          if (shareError.name !== "AbortError") setStatus("SHARE NOT COMPLETED","Your link is still available to copy.","warning");
        }
      });
      controls.append(copyButton,shareButton);
      button.replaceWith(controls);
      setStatus("SHARE LINK READY", "Your secure product link is ready. Share it with your audience.", "success");
    } catch (error) {
      button.textContent = "Try again";
      setStatus("SHARE LINK FAILED", error.message || "Please try again.", "error");
    } finally {
      button.disabled = false;
    }
  }

  if (authClient) {
    authClient.auth.onAuthStateChange((_event, session) => {
      window.setTimeout(() => {
        if (session) refreshSession();
        else refreshSession();
      },0);
    });
  }
  refreshSession();
})();
