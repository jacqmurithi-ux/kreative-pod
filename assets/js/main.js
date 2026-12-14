/* KREATIVE POD public marketplace shell.
 * Live catalogue contract: POST {action:"catalogue", creator_slug, product_slug,
 * search, sort, category, creator, min_rating, availability, limit, offset}.
 * Configure window.KP_CONFIG.marketplaceApi only after the public catalogue
 * Edge Function and its privacy-safe projections have been deployed and tested.
 */
(() => {
  const $ = (selector) => document.querySelector(selector);
  const state = { creator: "", product: "", search: "", sort: "recommended", category: "", filterCreator: "", rating: "", stock: "", offset: 0, limit: 18, loading: false };
  const config = window.KP_CONFIG || {};
  const apiUrl = typeof config.marketplaceApi === "string" ? config.marketplaceApi : "";
  const escapeHtml = (value) => String(value ?? "").replace(/[&<>"']/g, (char) => ({ "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#39;" }[char]));
  const money = (value) => new Intl.NumberFormat("en-KE", { style:"currency", currency:"KES", maximumFractionDigits:0 }).format(Number(value || 0));
  const query = new URLSearchParams(location.search);
  state.creator = query.get("creator") || "";
  state.product = query.get("product") || "";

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
        '<div class="product-creator">by ' + escapeHtml(product.creator_name) + '</div>';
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
    const heading = $("#catalogue-heading");
    heading.id = "creator-products";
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

  async function loadCatalogue(append = false) {
    if (!apiUrl) {
      $("#result-count").textContent = "Catalogue connection pending";
      return;
    }
    if (state.loading) return;
    state.loading = true;
    if (!append) state.offset = 0;
    $("#result-count").textContent = "Loading real creator products…";
    try {
      const response = await fetch(apiUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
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
          limit: state.limit,
          offset: state.offset
        })
      });
      if (!response.ok) throw new Error("Catalogue unavailable");
      const data = await response.json();
      if (!Array.isArray(data.products)) throw new Error("Catalogue response is invalid");
      renderProducts(data.products, append);
      renderCreators(data.creators || []);
      updateCreatorContext(data);
      $("#result-count").textContent = (data.total ?? data.products.length) + " products";
      fillOptions($("#filter-category"), data.categories || [], "slug", "name", "All categories");
      fillOptions($("#filter-creator"), data.creators || [], "slug", "display_name", "All creators");
      const more = data.has_more === true;
      $("#pagination").hidden = !more;
      state.offset += data.products.length;
      if (state.product && data.focused_product) {
        $("#catalogue-heading").textContent = "More from " + (data.entry_creator?.display_name || "this creator");
      }
    } catch {
      $("#result-count").textContent = "Catalogue temporarily unavailable";
      if (!append) $("#product-grid").innerHTML = '<div class="catalogue-empty"><div class="empty-symbol">✳</div><h3>We’ll be back shortly.</h3><p>Product discovery is temporarily unavailable. Please try again in a moment.</p></div>';
    } finally {
      state.loading = false;
    }
  }

  let searchTimer;
  $("#product-search").addEventListener("input", (event) => {
    state.search = event.target.value.trim();
    clearTimeout(searchTimer);
    searchTimer = setTimeout(() => loadCatalogue(), 300);
  });
  $("#sort-products").addEventListener("change", (event) => { state.sort = event.target.value; loadCatalogue(); });
  $("#filter-category").addEventListener("change", (event) => { state.category = event.target.value; loadCatalogue(); });
  $("#filter-creator").addEventListener("change", (event) => { state.filterCreator = event.target.value; loadCatalogue(); });
  $("#filter-rating").addEventListener("change", (event) => { state.rating = event.target.value; loadCatalogue(); });
  $("#filter-stock").addEventListener("change", (event) => { state.stock = event.target.value; loadCatalogue(); });
  $("#clear-filters").addEventListener("click", () => {
    state.category = state.filterCreator = state.rating = state.stock = "";
    $("#filter-category").value = $("#filter-creator").value = $("#filter-rating").value = $("#filter-stock").value = "";
    $("#product-search").value = "";
    state.search = "";
    loadCatalogue();
  });
  $("#load-more").addEventListener("click", () => loadCatalogue(true));

  // A creator-share landing is intentionally resolved by the trusted catalogue API:
  // it returns that creator's published products first and then union-wide results.
  loadCatalogue();
})();
