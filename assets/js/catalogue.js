(() => {
 const $=id=>document.getElementById(id), client=window.KP_SUPABASE;
 const status=$("catalogue-status"), root=$("products"); let all=[];
 const money=n=>"KSh "+Number(n||0).toLocaleString("en-KE");
 function render(){
  const term=$("search").value.trim().toLowerCase(), sort=$("sort").value;
  let rows=all.filter(p=>[p.title,p.description,p.creator?.display_name].some(v=>String(v||"").toLowerCase().includes(term)));
  if(sort==="price_asc")rows.sort((a,b)=>a.price_kes-b.price_kes);
  if(sort==="price_desc")rows.sort((a,b)=>b.price_kes-a.price_kes);
  if(!rows.length){root.innerHTML="";status.textContent=all.length?"No products match that search yet.":"No products have been published yet. Creator applications are open.";return;}
  status.textContent=rows.length+" published product"+(rows.length===1?"":"s");
  root.innerHTML=rows.map(p=>'<article class="product"><div class="visual">KP</div><div class="body"><h2>'+escapeHtml(p.title)+'</h2><p>'+escapeHtml(p.description||"")+'</p><div class="meta">'+escapeHtml(p.creator?.display_name||"Independent creator")+'</div><div class="price">'+money(p.price_kes)+'</div></div></article>').join("");
 }
 function escapeHtml(s){return String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));}
 async function load(){
  if(!client){status.textContent=window.KP_SUPABASE_ERROR||"Catalogue service unavailable.";return;}
  const {data,error}=await client.from("kp_products").select("id,title,description,price_kes,created_at,creator:kp_creators(display_name,slug)").eq("status","published").order("created_at",{ascending:false}).limit(100);
  if(error){status.textContent="The catalogue is temporarily unavailable. Please try again later.";return;}
  all=data||[];render();
 }
 $("search").addEventListener("input",render);$("sort").addEventListener("change",render);load();
})();