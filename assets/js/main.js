/* KREATIVE POD public marketplace shell.
 * Live catalogue contract: POST {action:"catalogue", creator_slug, product_slug,
 * search, sort, category, creator, min_rating, availability, limit, offset}.
 * The public function URL is configured in index.html; the endpoint must be deployed
 * and its public projections validated before production Pages cutover.
 */
(() => {
  const $ = (selector) => document.querySelector(selector);
  const query = new URLSearchParams(location.search);
  const state = { creator: query.get("creator") || "", product: query.get("product") || "", ref: query.get("ref") || "", shareError: false, search: query.get("q") || "", sort: query.get("sort") || "recommended", category: query.get("category") || "", filterCreator: query.get("by") || "", rating: query.get("rating") || "", stock: query.get("stock") || "", condition: query.get("condition") || "", minPrice: query.get("min_price") || "", maxPrice: query.get("max_price") || "", offset: 0, limit: 18, loading: false, requestId: 0 };
  const config = window.KP_CONFIG || {};
  const apiUrl = typeof config.marketplaceApi === "string" ? config.marketplaceApi : "";
  const escapeHtml = (value) => String(value ?? "").replace(/[&<>"']/g, (char) => ({ "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#39;" }[char]));
  const money = (value) => new Intl.NumberFormat("en-KE", { style:"currency", currency:"KES", maximumFractionDigits:0 }).format(Number(value || 0));
  $("#product-search").value = state.search;
  $("#sort-products").value = state.sort;
  $("#filter-rating").value = state.rating;
  $("#filter-stock").value = state.stock;
  $("#filter-condition").value = state.condition;
  $("#filter-min-price").value = state.minPrice;
  $("#filter-max-price").value = state.maxPrice;

  function syncUrl() {
    const params = new URLSearchParams();
    const values = {creator:state.creator,product:state.product,ref:state.ref,q:state.search,sort:state.sort,category:state.category,by:state.filterCreator,rating:state.rating,stock:state.stock,condition:state.condition,min_price:state.minPrice,max_price:state.maxPrice};
    for (const [key,value] of Object.entries(values)) if (value) params.set(key,value);
    history.replaceState({}, "", location.pathname + (params.toString() ? "?" + params.toString() : "") + "#shop");
  }

  $("#year").textContent = new Date().getFullYear();

  $("#support-details-button").addEventListener("click", () => {
    const panel = $("#support-details");
    const open = panel.hidden;
    panel.hidden = !open;
    $("#support-details-button").setAttribute("aria-expanded", String(open));
    $("#support-details-button").lastElementChild.textContent = open ? "↘" : "↗";
  });

  const mobileMenu = $(".mobile-menu");
  mobileMenu.addEventListener("click", () => {
    const open = mobileMenu.getAttribute("aria-expanded") !== "true";
    mobileMenu.setAttribute("aria-expanded", String(open));
    const nav = $(".desktop-nav");
    nav.classList.toggle("mobile-open", open);
    mobileMenu.textContent = open ? "×" : "☰";
  });
  $(".desktop-nav").addEventListener("click", (event) => {
    if (event.target.closest("a")) {
      $(".desktop-nav").classList.remove("mobile-open");
      mobileMenu.setAttribute("aria-expanded", "false");
      mobileMenu.textContent = "☰";
    }
  });

  $("#filter-toggle").addEventListener("click", () => {
    const panel = $("#filter-panel");
    panel.hidden = !panel.hidden;
    $("#filter-toggle").setAttribute("aria-expanded", String(!panel.hidden));
  });

  function shareUrl(product) {
    const url = new URL(location.href);
    url.search = "";
    url.hash = "shop";
    url.searchParams.set("creator", product.creator_slug);
    url.searchParams.set("product", product.slug);
    return url.toString();
  }

  async function shareProduct(product) {
    const url = shareUrl(product);
    const title = product.title || "Discover this product on KREATIVE POD";
    const text = "Discover " + title + " by " + (product.creator_name || "an independent creator") + " on KREATIVE POD — Union for Creators.";
    if (navigator.share) {
      try { await navigator.share({ title, text, url }); return; } catch (error) { if (error.name === "AbortError") return; }
    }
    try {
      await navigator.clipboard.writeText(url);
      const button = document.querySelector('[data-share="' + CSS.escape(product.id) + '"]');
      if (button) { button.textContent = "✓"; button.setAttribute("aria-label", "Product link copied"); }
    } catch {
      window.prompt("Copy this product link", url);
    }
  }

  function renderFocusedProduct(product, creator) {
    const panel = $("#focused-product");
    if (!product) { panel.hidden = true; panel.innerHTML = ""; return; }
    panel.hidden = false;
    const image = product.image_url ? '<img loading="lazy" src="' + escapeHtml(product.image_url) + '" alt="' + escapeHtml(product.image_alt || product.title) + '">' : '<div class="product-image-fallback">✳</div>';
    panel.innerHTML = '<div class="focused-product-copy"><p class="eyebrow">SHARED BY ' + escapeHtml(creator?.display_name || product.creator_name) + '</p><h3>' + escapeHtml(product.title) + '</h3><p>' + escapeHtml(product.description || "Discover this creator’s work and explore more from the union.") + '</p><div class="focused-product-actions"><strong>' + money(product.price_kes) + '</strong><button class="button button-dark" id="share-focused-product" type="button">Share product ↗</button></div></div><div class="focused-product-image">' + image + '</div>';
    $("#share-focused-product").addEventListener("click", () => shareProduct(product));
  }

  function renderActiveFilters() {
    const host = $("#active-context");
    host.querySelectorAll(".filter-chip").forEach(node => node.remove());
    const chips = [];
    if (state.search) chips.push(["Search: " + state.search,"search"]);
    if (state.category) chips.push(["Category: " + ($("#filter-category").selectedOptions[0]?.textContent || state.category),"category"]);
    if (state.filterCreator) chips.push(["Creator: " + ($("#filter-creator").selectedOptions[0]?.textContent || state.filterCreator),"filterCreator"]);
    if (state.rating) chips.push([state.rating + "★ and up","rating"]);
    if (state.stock) chips.push(["In stock","stock"]);
    if (state.condition) chips.push([state.condition.replace("_"," "),"condition"]);
    if (state.minPrice) chips.push(["From " + money(state.minPrice),"minPrice"]);
    if (state.maxPrice) chips.push(["Up to " + money(state.maxPrice),"maxPrice"]);
    for (const [label,key] of chips) {
      const chip = document.createElement("button");
      chip.type = "button"; chip.className = "filter-chip"; chip.textContent = label + " ×";
      chip.addEventListener("click", () => {
        const map = {search:"search",category:"category",filterCreator:"filterCreator",rating:"rating",stock:"stock",condition:"condition",minPrice:"minPrice",maxPrice:"maxPrice"};
        state[map[key]] = "";
        const selectors = {search:"#product-search",category:"#filter-category",filterCreator:"#filter-creator",rating:"#filter-rating",stock:"#filter-stock",condition:"#filter-condition",minPrice:"#filter-min-price",maxPrice:"#filter-max-price"};
        $(selectors[key]).value = "";
        syncUrl(); loadCatalogue();
      });
      host.append(chip);
    }
    if (chips.length) {
      const clear = document.createElement("button"); clear.type="button"; clear.className="filter-chip filter-chip-clear"; clear.textContent="Clear all";
      clear.addEventListener("click", () => $("#clear-filters").click()); host.append(clear); host.hidden=false;
    } else if (!state.creator) host.hidden=true;
  }

  function renderProducts(products, append = false) {
    const grid = $("#product-grid");
    if (!append) grid.innerHTML = "";
    if (!products.length && !append) {
      grid.innerHTML = '<div class="catalogue-empty"><div class="empty-symbol">✳</div><h3>No products match those filters.</h3><p>Try a different search or clear some filters to discover more creators.</p></div>';
      return;
    }
    for (const product of products) {
      const image = product.image_url ? '<img loading="lazy" src="' + escapeHtml(product.image_url) + '" alt="' + escapeHtml(product.title) + '">' : '<div class="product-image-fallback">✳</div>';
      const card = document.createElement("article");
      card.className = "product-card";
      card.innerHTML = '<a href="' + escapeHtml(shareUrl(product)) + '" class="product-image" aria-label="View ' + escapeHtml(product.title) + '">' + image + '</a>' +
        '<button class="product-share" type="button" data-share="' + escapeHtml(product.id) + '" aria-label="Share ' + escapeHtml(product.title) + '">↗</button>' +
        '<div class="product-meta"><span>' + escapeHtml(product.category_name || "CREATOR PICK") + '</span><span class="product-rating">' + (product.rating_count ? "★ " + Number(product.average_rating).toFixed(1) + " · " + Number(product.rating_count) : "New") + '</span></div>' +
        '<h4>' + escapeHtml(product.title) + '</h4><div class="product-price">' + money(product.price_kes) + '</div>' +
        '<div class="product-creator">by ' + escapeHtml(product.creator_name) + '</div>' +
        '<div class="product-card-status">' + (product.condition === "made_to_order" ? "Made to order" : product.in_stock ? "In stock" : "Currently unavailable") + '</div>';
      card.querySelector(".product-share").addEventListener("click", () => shareProduct(product));
      grid.append(card);
    }
  }

  function renderCreators(creators) {
    const rail = $("#creator-rail");
    rail.querySelectorAll(".creator-link").forEach((node) => node.remove());
    const empty = rail.querySelector(".creator-rail-empty");
    if (!creators.length) { empty.hidden = false; return; }
    empty.hidden = true;
    for (const creator of creators.slice(0, 8)) {
      const link = document.createElement("a");
      link.className = "creator-link";
      link.href = "?creator=" + encodeURIComponent(creator.slug) + "#shop";
      link.innerHTML = '<span class="creator-avatar">' + escapeHtml((creator.display_name || "C").slice(0,1).toUpperCase()) + '</span><span><b>' + escapeHtml(creator.display_name) + '</b><small>' + Number(creator.product_count || 0) + ' products</small></span><i>↗</i>';
      rail.append(link);
    }
  }

  function updateCreatorContext(data) {
    const entry = $("#creator-entry");
    const creator = data?.entry_creator;
    if (!state.creator || !creator) { entry.hidden = true; return; }
    entry.hidden = false;
    $("#creator-entry-title").textContent = creator.display_name;
    $("#creator-entry-copy").textContent = "You arrived through " + creator.display_name + ". Their products are shown first; the wider union is just below.";
    $("#creator-entry-link").href = "#creator-products";
    $("#catalogue-heading").textContent = "More from " + creator.display_name;
    $("#active-context").hidden = false;
    $("#active-context").textContent = "Showing " + creator.display_name + " first · Continue below to discover the wider creator union.";
  }

  function fillOptions(select, items, valueKey, labelKey, firstLabel) {
    const current = select.value;
    select.innerHTML = '<option value="">' + firstLabel + '</option>';
    for (const item of items || []) {
      const option = document.createElement("option");
      option.value = item[valueKey];
      option.textContent = item[labelKey];
      select.append(option);
    }
    if ([...select.options].some((option) => option.value === current)) select.value = current;
  }

  let activeController = null;
  async function loadCatalogue(append = false) {
    if (!apiUrl) {
      $("#result-count").textContent = "Catalogue connection pending";
      return;
    }
    if (append && state.loading) return;
    if (activeController) activeController.abort();
    activeController = new AbortController();
    const controller = activeController;
    const requestId = ++state.requestId;
    state.loading = true;
    if (!append) state.offset = 0;
    $("#result-count").textContent = "Loading real creator products…";
    try {
      const response = await fetch(apiUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        signal: controller.signal,
        body: JSON.stringify({
          action: "catalogue",
          creator_slug: state.creator || null,
          product_slug: state.product || null,
          search: state.search,
          sort: state.sort,
          category: state.category,
          creator: state.filterCreator,
          min_rating: state.rating ? Number(state.rating) : null,
          availability: state.stock || null,
          condition: state.condition || null,
          min_price_kes: state.minPrice === "" ? null : Number(state.minPrice),
          max_price_kes: state.maxPrice === "" ? null : Number(state.maxPrice),
          limit: state.limit,
          offset: state.offset
        })
      });
      if (!response.ok) throw new Error("Catalogue unavailable");
      const data = await response.json();
      if (requestId !== state.requestId) return;
      if (!Array.isArray(data.products)) throw new Error("Catalogue response is invalid");
      if (!append && state.product && data.focused_product) {
        const focused = data.products.find(product => product.slug === state.product);
        renderFocusedProduct(focused || null, data.entry_creator);
        renderProducts(focused ? data.products.filter(product => product.id !== focused.id) : data.products, false);
      } else renderProducts(data.products, append);
      renderCreators(data.creators || []);
      updateCreatorContext(data);
      $("#result-count").textContent = (data.total ?? data.products.length) + " products";
      fillOptions($("#filter-category"), data.categories || [], "slug", "name", "All categories");
      fillOptions($("#filter-creator"), data.creators || [], "slug", "display_name", "All creators");
      if (state.category) $("#filter-category").value = state.category;
      if (state.filterCreator) $("#filter-creator").value = state.filterCreator;
      const more = data.has_more === true;
      $("#pagination").hidden = !more;
      state.offset += data.products.length;
      if (state.product && data.focused_product) $("#catalogue-heading").textContent = "More from " + (data.entry_creator?.display_name || "this creator");
      renderActiveFilters();
    } catch (error) {
      if (error.name === "AbortError" || requestId !== state.requestId) return;
      $("#result-count").textContent = "Catalogue temporarily unavailable";
      if (!append) $("#product-grid").innerHTML = '<div class="catalogue-empty"><div class="empty-symbol">✳</div><h3>We’ll be back shortly.</h3><p>Product discovery is temporarily unavailable. Please try again in a moment.</p></div>';
    } finally {
      if (requestId === state.requestId) state.loading = false;
    }
  }

  let searchTimer;
  $("#product-search").addEventListener("input", (event) => {
    state.search = event.target.value.trim();
    clearTimeout(searchTimer);
    searchTimer = setTimeout(() => { syncUrl(); loadCatalogue(); }, 300);
  });
  $("#sort-products").addEventListener("change", (event) => { state.sort = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-category").addEventListener("change", (event) => { state.category = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-creator").addEventListener("change", (event) => { state.filterCreator = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-rating").addEventListener("change", (event) => { state.rating = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-stock").addEventListener("change", (event) => { state.stock = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-condition").addEventListener("change", (event) => { state.condition = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-min-price").addEventListener("change", (event) => { state.minPrice = event.target.value; syncUrl(); loadCatalogue(); });
  $("#filter-max-price").addEventListener("change", (event) => { state.maxPrice = event.target.value; syncUrl(); loadCatalogue(); });
  $("#clear-filters").addEventListener("click", () => {
    state.category = state.filterCreator = state.rating = state.stock = state.condition = state.minPrice = state.maxPrice = state.search = "";
    ["#filter-category","#filter-creator","#filter-rating","#filter-stock","#filter-condition","#filter-min-price","#filter-max-price","#product-search"].forEach(selector => $(selector).value = "");
    syncUrl(); loadCatalogue();
  });
  $("#load-more").addEventListener("click", () => loadCatalogue(true));

  // Opaque creator share links are resolved server-side before the catalogue is queried.
  // Invalid/expired links fall back to the wider public marketplace without exposing drafts.
  async function startMarketplace() {
    if (state.ref && apiUrl) {
      try {
        const response = await fetch(apiUrl, {
          method:"POST", headers:{"Content-Type":"application/json"},
          body:JSON.stringify({action:"share_resolve",share_token:state.ref})
        });
        if (!response.ok) throw new Error("Share link unavailable");
        const resolved = await response.json();
        if (!resolved.creator?.slug || !resolved.product?.slug) throw new Error("Invalid share response");
        state.creator = resolved.creator.slug;
        state.product = resolved.product.slug;
        syncUrl();
      } catch {
        state.shareError = true;
        state.ref = "";
        state.creator = "";
        state.product = "";
        syncUrl();
      }
    }
    await loadCatalogue();
    if (state.shareError) {
      $("#catalogue-heading").textContent = "Explore the wider union";
      $("#active-context").hidden = false;
      $("#active-context").textContent = "That shared product link is no longer available. You can still discover other creators and products below.";
      $("#result-count").textContent = "Shared product unavailable · showing the marketplace";
    }
  }
  startMarketplace();
})();
