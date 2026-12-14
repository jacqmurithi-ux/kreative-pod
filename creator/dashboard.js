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

  function renderProducts(products, creators) {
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
        (published ? '<button class="primary-button creator-share-button" type="button" data-share-product="' + escapeHtml(product.id) + '">Create share link</button>' :
        '<span class="creator-share-unavailable">Share available after publication</span>') +
        '</article>';
    }).join("");
    productList.querySelectorAll("[data-share-product]").forEach(button => {
      button.addEventListener("click", () => createShareLink(button.dataset.shareProduct, button));
    });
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
    const [{data:creators,error:creatorError},{data:products,error:productError}] = await Promise.all([
      authClient.from("kp_creators").select("id,slug,display_name,status").in("id",creatorIds),
      authClient.from("kp_products").select("id,creator_id,slug,title,price_kes,status,condition,created_at").in("creator_id",creatorIds).order("created_at",{ascending:false}).limit(100)
    ]);
    if (creatorError || productError) {
      setStatus("DATA UNAVAILABLE", "Creator catalogue could not be loaded. Please retry; no data has been changed.", "error");
      return;
    }
    const activeCreators = (creators || []).filter(c => c.status === "active");
    const activeIds = new Set(activeCreators.map(c => c.id));
    const ownProducts = (products || []).filter(p => activeIds.has(p.creator_id));
    $("#creator-profile-name").textContent = activeCreators.length === 1 ? activeCreators[0].display_name : activeCreators.length + " creator profiles";
    $("#creator-profile-state").textContent = "Authenticated creator";
    $("#creator-avatar").textContent = (activeCreators[0]?.display_name || "KP").slice(0,2).toUpperCase();
    setStatus("CONNECTED", "Signed in securely. Showing products belonging to your active creator membership.", "success");
    signOutButton.hidden = false;
    renderProducts(ownProducts, activeCreators);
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
