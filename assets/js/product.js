(() => {
 const status=document.getElementById("detail-status"),root=document.getElementById("product-detail"),client=window.KP_SUPABASE;
 const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 const money=n=>"KSh "+Number(n||0).toLocaleString("en-KE");
 const slug=new URLSearchParams(location.search).get("slug");
 async function load(){
  if(!slug){status.textContent="No product was selected. Return to the catalogue.";return;}
  if(!client){status.textContent=window.KP_SUPABASE_ERROR||"Product service unavailable.";return;}
  const {data:p,error}=await client.from("kp_products").select("id,title,slug,description,price_kes,condition,creator_id,created_at,creator:kp_creators(display_name,slug,bio),category:kp_categories(name,slug)").eq("slug",slug).eq("status","published").maybeSingle();
  if(error){status.textContent="This product could not be loaded right now.";return;}
  if(!p){status.textContent="This product is unavailable or is no longer published.";return;}
  const {data:variants,error:variantError}=await client.from("kp_product_variants").select("id,sku,size_label,color_label,attributes,price_override_kes,inventory:kp_variant_inventory(quantity_on_hand,quantity_reserved)").eq("product_id",p.id);
  const initials=p.title.trim().split(/\\s+/).slice(0,2).map(x=>x[0]).join("").toUpperCase();
  const variantMarkup=variantError?"":(variants||[]).map(v=>{
   const available=(v.inventory||[]).some(i=>Number(i.quantity_on_hand)-Number(i.quantity_reserved)>0);
   const labels=[v.size_label,v.color_label,Object.entries(v.attributes||{}).map(([k,val])=>k+": "+val).join(", ")].filter(Boolean).join(" · ");
   return '<div class="variant"><strong>'+esc(labels||"Standard option")+'</strong>'+(v.price_override_kes!==null?'<span> · '+money(v.price_override_kes)+'</span>':"")+'<p class="detail-meta">'+(available?"Available":"Availability to be confirmed")+'</p></div>';
  }).join("");
  root.innerHTML='<div class="detail-visual" aria-hidden="true"><span>'+esc(initials)+'</span></div><div class="detail-body"><p class="eyebrow">'+esc(p.category?.name||"Independent creation")+'</p><h1>'+esc(p.title)+'</h1><p class="detail-meta">Created by '+esc(p.creator?.display_name||"Independent creator")+(p.condition?" · "+esc(p.condition.replaceAll("_"," ")):"")+'</p><div class="detail-price">'+money(p.price_kes)+'</div><p>'+esc(p.description||"No product description has been added yet.")+'</p>'+(p.creator?.bio?'<p class="detail-meta">'+esc(p.creator.bio)+'</p>':"")+(variantMarkup?'<h2>Options</h2><div class="variant-list">'+variantMarkup+'</div>':"")+'<p class="notice">Ordering and payment are not enabled on this product page yet. We will add the shared cart after its order and payment flow is verified.</p></div>';
  root.hidden=false;status.textContent="";
 }
 load();
})();