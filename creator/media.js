(() => {
 const client=window.KP_SUPABASE,product=document.getElementById("product"),status=document.getElementById("status"),items=document.getElementById("items"),upload=document.getElementById("upload");
 let user,creator;
 const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 async function init(){
  if(!client){status.textContent=window.KP_SUPABASE_ERROR||"Service unavailable";return;}
  const {data:{user:u}}=await client.auth.getUser();user=u;
  if(!user){location.replace("login.html");return;}
  const {data:members,error}=await client.from("kp_creator_members").select("creator_id,kp_creators(id,status)").eq("user_id",user.id).eq("status","active");
  if(error){status.textContent="Could not verify creator membership.";return;}
  const member=(members||[]).find(m=>m.kp_creators?.status==="active");
  if(!member){status.textContent="Active creator membership required.";return;}
  creator=member.creator_id;
  const {data:products,error:pe}=await client.from("kp_products").select("id,title,status").eq("creator_id",creator).in("status",["draft","published"]).order("created_at",{ascending:false});
  if(pe){status.textContent="Could not load your products.";return;}
  product.innerHTML='<option value="">Choose a product</option>'+(products||[]).map(p=>'<option value="'+esc(p.id)+'">'+esc(p.title)+' · '+esc(p.status)+'</option>').join("");
  await loadItems();
 }
 async function loadItems(){
  const {data,error}=await client.from("kp_product_media").select("id,product_id,staging_object_path,alt_text,status,created_at,review_note").eq("creator_id",creator).order("created_at",{ascending:false});
  if(error){items.textContent="Unable to load submitted images.";return;}
  const rows=data||[];
  if(!rows.length){items.innerHTML='<p class="muted">No images submitted yet.</p>';return;}
  items.innerHTML=rows.map(r=>'<article class="item"><div class="thumb" data-path="'+esc(r.staging_object_path)+'"></div><div><strong>'+esc((product.selectedOptions[0]?.textContent||"Product image"))+'</strong><p>'+esc(r.alt_text)+'</p><p class="muted">Status: '+esc(r.status)+(r.review_note?' · '+esc(r.review_note):"")+'</p>'+(r.status==="pending"?'<button data-delete="'+esc(r.id)+'">Delete pending image</button>':"")+'</div></article>').join("");
  for(const el of items.querySelectorAll(".thumb")){const {data}=await client.storage.from("kp-product-media-staging").createSignedUrl(el.dataset.path,300);if(data?.signedUrl)el.innerHTML='<img alt="" src="'+esc(data.signedUrl)+'">';}
  items.querySelectorAll("[data-delete]").forEach(b=>b.addEventListener("click",()=>remove(b.dataset.delete,b)));
 }
 async function remove(id,button){
  button.disabled=true;
  const {data:row,error}=await client.from("kp_product_media").select("id,staging_object_path,status").eq("id",id).eq("creator_id",creator).single();
  if(error||!row||row.status!=="pending"){status.textContent="Only your pending images can be deleted.";button.disabled=false;return;}
  const {error:delError}=await client.storage.from("kp-product-media-staging").remove([row.staging_object_path]);
  if(delError){status.textContent="Could not delete the private image.";button.disabled=false;return;}
  const {error:dbError}=await client.from("kp_product_media").delete().eq("id",id).eq("creator_id",creator);
  status.textContent=dbError?"Image file removed; metadata cleanup needs administrator attention.":"Pending image deleted.";
  await loadItems();
 }
 upload.addEventListener("click",async()=>{
  status.textContent="";
  const file=document.getElementById("file").files[0],productId=product.value,alt=document.getElementById("alt").value.trim();
  if(!productId||!file||!alt){status.textContent="Choose a product, image and image description.";return;}
  if(!["image/jpeg","image/png","image/webp"].includes(file.type)||file.size>5242880){status.textContent="Use JPEG, PNG or WebP up to 5 MB.";return;}
  upload.disabled=true;status.textContent="Uploading privately…";
  const ext={ "image/jpeg":"jpg","image/png":"png","image/webp":"webp"}[file.type];
  const path=creator+"/"+productId+"/"+crypto.randomUUID()+"."+ext;
  const {error:upError}=await client.storage.from("kp-product-media-staging").upload(path,file,{contentType:file.type,upsert:false});
  if(upError){status.textContent=upError.message;upload.disabled=false;return;}
  const {error:rowError}=await client.from("kp_product_media").insert({product_id:productId,creator_id:creator,staging_object_path:path,alt_text:alt,status:"pending"});
  if(rowError){await client.storage.from("kp-product-media-staging").remove([path]);status.textContent="Image upload could not be registered: "+rowError.message;upload.disabled=false;return;}
  status.textContent="Image uploaded privately and submitted for review.";
  document.getElementById("file").value="";document.getElementById("alt").value="";
  await loadItems();upload.disabled=false;
 });
 init();
})();