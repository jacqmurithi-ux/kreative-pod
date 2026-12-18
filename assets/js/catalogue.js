(() => {
  const $ = id => document.getElementById(id), client = window.KP_SUPABASE;
  const status = $("catalogue-status"), root = $("products");
  const money = n => "KSh " + Number(n || 0).toLocaleString("en-KE");
  const esc = v => String(v ?? "").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  let products=[], cart=readCart();
  function readCart(){try{const x=JSON.parse(localStorage.getItem("kp2-cart")||"[]");return Array.isArray(x)?x:[]}catch{return[]}}
  function saveCart(){localStorage.setItem("kp2-cart",JSON.stringify(cart));updateCart()}
  function updateCart(){
    $("cart-count").textContent=cart.reduce((n,x)=>n+x.quantity,0);
    $("cart-lines").innerHTML=cart.length?cart.map((x,i)=>'<div class="cart-line"><div><strong>'+esc(x.title)+'</strong><small>'+esc(x.variantTitle)+' · '+x.quantity+' × '+money(x.price)+'</small></div><button type="button" data-remove="'+i+'">Remove</button></div>').join(""):'<p class="cart-empty">Your bag is empty. Find something original.</p>';
    $("cart-subtotal").textContent=money(cart.reduce((n,x)=>n+x.price*x.quantity,0));
  }
  function minPrice(p){return Math.min(p.price_kes,...(p.variants||[]).map(v=>v.price_kes??p.price_kes))}
  function render(){
    const term=$("search").value.trim().toLowerCase(), category=$("category").value, sort=$("sort").value;
    let rows=products.filter(p=>(!category||p.category?.slug===category)&&[p.title,p.description,p.creator?.display_name,p.category?.name].some(v=>String(v||"").toLowerCase().includes(term)));
    if(sort==="price_asc")rows.sort((a,b)=>minPrice(a)-minPrice(b)); if(sort==="price_desc")rows.sort((a,b)=>minPrice(b)-minPrice(a));
    if(!rows.length){root.innerHTML="";status.textContent=products.length?"No products match those filters.":"The marketplace is getting ready. Creator applications are open.";return}
    status.textContent=rows.length+" published product"+(rows.length===1?"":"s");
    root.innerHTML=rows.map(p=>{
      const variants=(p.variants||[]).filter(v=>v.active);
      const opts=variants.map(v=>{const stock=(v.inventory||[]).reduce((n,x)=>n+Math.max(0,(x.on_hand||0)-(x.reserved||0)),0);return '<option value="'+esc(v.id)+'" data-price="'+(v.price_kes??p.price_kes)+'" data-stock="'+stock+'">'+esc(v.title)+' · '+(stock>0?stock+" available":"Out of stock")+'</option>'}).join("");
      const first=variants[0], price=first?.price_kes??p.price_kes;
      return '<article class="product"><div class="product-visual">'+(p.featured_image_path?'<img loading="lazy" src="'+esc(p.featured_image_path)+'" alt="'+esc(p.title)+'">':'<span>KP</span>')+'<small>INDEPENDENT CREATOR</small></div><div class="product-body"><p class="creator-name">'+esc(p.creator?.display_name||"KREATIVE POD Creator")+'</p><h2>'+esc(p.title)+'</h2><p class="description">'+esc(p.description||"Made with care by an independent creator.")+'</p><div class="product-price" data-price-label>'+money(price)+'</div>'+(variants.length?'<label class="variant-label">Choose an option<select class="variant-select">'+opts+'</select></label>':'<p class="stock-note">Availability confirmed at checkout</p>')+'<button class="add-button" type="button" data-add="'+esc(p.id)+'" '+(variants.length&&Number(first?.inventory?.[0]?.on_hand||0)<=Number(first?.inventory?.[0]?.reserved||0)?"disabled":"")+'>'+ (variants.length?"Add to bag":"Options coming soon")+'</button></div></article>';
    }).join("");
  }
  async function load(){
    if(!client){status.textContent=window.KP_SUPABASE_ERROR||"Catalogue service unavailable.";return}
    const {data,error}=await client.from("kp_products").select("id,title,description,price_kes,featured_image_path,created_at,creator:kp_creators(display_name,slug),category:kp_categories(name,slug),variants:kp_product_variants(id,title,price_kes,active,inventory:kp_variant_inventory(on_hand,reserved))").eq("status","published").order("created_at",{ascending:false}).limit(100);
    if(error){console.error("KREATIVE POD catalogue:",error);status.textContent="The catalogue is temporarily unavailable. Please try again later.";return}
    products=data||[];const cats=[...new Map(products.filter(p=>p.category).map(p=>[p.category.slug,p.category])).values()];
    $("category").insertAdjacentHTML("beforeend",cats.map(c=>'<option value="'+esc(c.slug)+'">'+esc(c.name)+'</option>').join(""));render();
  }
  $("search").addEventListener("input",render);$("sort").addEventListener("change",render);$("category").addEventListener("change",render);
  root.addEventListener("change",e=>{if(!e.target.matches(".variant-select"))return;const card=e.target.closest(".product"),o=e.target.selectedOptions[0];card.querySelector("[data-price-label]").textContent=money(o.dataset.price);card.querySelector("[data-add]").disabled=Number(o.dataset.stock)<1});
  root.addEventListener("click",e=>{const b=e.target.closest("[data-add]");if(!b)return;const p=products.find(x=>x.id===b.dataset.add),card=b.closest(".product"),s=card.querySelector(".variant-select");if(!p||!s)return;const v=p.variants.find(x=>x.id===s.value),o=s.selectedOptions[0],stock=Number(o.dataset.stock);if(!v||stock<1)return;const existing=cart.find(x=>x.variantId===v.id);if(existing){if(existing.quantity>=stock)return;existing.quantity++}else cart.push({productId:p.id,variantId:v.id,title:p.title,variantTitle:v.title,price:Number(o.dataset.price),quantity:1,stock});saveCart();b.textContent="Added ✓";setTimeout(()=>b.textContent="Add to bag",1000)});
  $("cart-toggle").addEventListener("click",()=>$("cart-panel").hidden=!$("cart-panel").hidden);$("cart-close").addEventListener("click",()=>$("cart-panel").hidden=true);
  $("cart-lines").addEventListener("click",e=>{const b=e.target.closest("[data-remove]");if(!b)return;cart.splice(Number(b.dataset.remove),1);saveCart()});
  $("checkout-button").addEventListener("click", async () => {
    const button=$("checkout-button"), note=$("checkout-status"), email=$("checkout-email").value.trim();
    if(!client){note.textContent="Checkout service is not configured.";return}
    if(!cart.length){note.textContent="Your bag is empty.";return}
    if(!/^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$/.test(email)){note.textContent="Enter a valid email address.";return}
    button.disabled=true;button.textContent="Preparing secure checkout…";note.textContent="Checking current prices and reserving available stock.";
    try{
      const {data,error}=await client.functions.invoke("checkout",{body:{email,items:cart.map(x=>({variant_id:x.variantId,quantity:x.quantity}))}});
      if(error||!data?.authorization_url)throw new Error(data?.error||error?.message||"Could not start payment.");
      note.textContent="Order "+data.order_number+" created. Redirecting to Paystack…";
      localStorage.setItem("kp2-pending-order",JSON.stringify({order_number:data.order_number,reference:data.reference,amount_kes:data.amount_kes}));
      window.location.assign(data.authorization_url);
    }catch(error){note.textContent=error.message||"Checkout failed. Please try again.";button.disabled=false;button.textContent="Continue to secure payment"}
  });
  $("year").textContent=new Date().getFullYear();updateCart();load();
})();