(() => {
  const $ = id => document.getElementById(id);
  const client = window.KP_SUPABASE;
  const status = $("catalogue-status"), root = $("products");
  let all = [];
  const money = n => "KSh " + Number(n || 0).toLocaleString("en-KE");
  const esc = value => String(value ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  function render() {
    const term = $("search").value.trim().toLowerCase(), sort = $("sort").value;
    let rows = all.filter(p => [p.title,p.description,p.creator?.display_name,p.category?.name].some(v => String(v || "").toLowerCase().includes(term)));
    if (sort === "price_asc") rows.sort((a,b) => a.price_kes-b.price_kes);
    if (sort === "price_desc") rows.sort((a,b) => b.price_kes-a.price_kes);
    if (sort === "newest") rows.sort((a,b) => new Date(b.created_at)-new Date(a.created_at));
    if (!rows.length) {
      root.innerHTML = "";
      status.textContent = all.length ? "No products match that search yet." : "No products have been published yet. Creator applications are open.";
      return;
    }
    status.textContent = rows.length + " published product" + (rows.length === 1 ? "" : "s");
    root.innerHTML = rows.map(p => {
      const initials = p.title.trim().split(/\\s+/).slice(0,2).map(x=>x[0]).join("").toUpperCase();
      return '<article class="product"><a class="product-link" href="product.html?slug='+encodeURIComponent(p.slug)+'" aria-label="View '+esc(p.title)+'"><div class="visual" aria-hidden="true"><span>'+esc(initials)+'</span><small>CREATOR-MADE</small></div><div class="body"><p class="category">'+esc(p.category?.name || "Independent creation")+'</p><h2>'+esc(p.title)+'</h2><p>'+esc(p.description || "Discover the story behind this creator-made product.")+'</p><div class="meta">By '+esc(p.creator?.display_name || "Independent creator")+'</div><div class="price">'+money(p.price_kes)+'</div><span class="detail-link">View product →</span></div></a></article>';
    }).join("");
  }
  async function load() {
    if (!client) { status.textContent = window.KP_SUPABASE_ERROR || "Catalogue service unavailable."; return; }
    const {data,error} = await client.from("kp_products")
      .select("id,title,slug,description,price_kes,condition,created_at,creator:kp_creators(display_name,slug),category:kp_categories(name,slug)")
      .eq("status","published").order("created_at",{ascending:false}).limit(100);
    if (error) { status.textContent = "The catalogue is temporarily unavailable. Please try again later."; return; }
    all = data || []; render();
  }
  $("search").addEventListener("input",render);
  $("sort").addEventListener("change",render);
  load();
})();