(() => {
 const client=window.KP_SUPABASE,queue=document.getElementById("queue"),status=document.getElementById("status");
 const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
 async function load(){
  if(!client){status.textContent=window.KP_SUPABASE_ERROR||"Service unavailable";return;}
  const {data:{user}}=await client.auth.getUser();
  if(!user){location.replace("login.html");return;}
  const {data:rows,error}=await client.rpc("kp_list_product_media_for_review");
  if(error){status.textContent=error.message.includes("administrator")?"Marketplace administrator access required.": "Could not load moderation queue: "+error.message;return;}
  status.textContent=(rows||[]).length+" image(s) awaiting review.";
  if(!rows?.length){queue.innerHTML='<p class="muted">The moderation queue is empty.</p>';return;}
  queue.innerHTML=rows.map(r=>'<article class="item" data-id="'+esc(r.id)+'"><div class="preview" data-path="'+esc(r.staging_object_path)+'"></div><div><h2>'+esc(r.product_title)+'</h2><p class="muted">Creator: '+esc(r.creator_name)+' · Submitted '+new Date(r.created_at).toLocaleString()+'</p><p>'+esc(r.alt_text)+'</p><label>Review note<textarea class="note" maxlength="2000"></textarea></label><div class="actions"><button data-approve>Approve and publish</button><button class="reject" data-reject>Reject</button></div></div></article>').join("");
  for(const el of queue.querySelectorAll(".preview")){const {data,error:downloadError}=await client.storage.from("kp-product-media-staging").download(el.dataset.path);if(downloadError){el.textContent="Preview unavailable";continue;}const url=URL.createObjectURL(data);el.innerHTML='<img alt="Submitted product image preview" src="'+url+'">';}
  queue.querySelectorAll("[data-approve]").forEach(b=>b.addEventListener("click",()=>decide(b.closest(".item"),"approved")));
  queue.querySelectorAll("[data-reject]").forEach(b=>b.addEventListener("click",()=>decide(b.closest(".item"),"rejected")));
 }
 async function decide(card,decision){
  const buttons=card.querySelectorAll("button");buttons.forEach(b=>b.disabled=true);
  const id=card.dataset.id,note=card.querySelector(".note").value.trim();
  let publicPath=null;
  if(decision==="approved"){
   const {data:row,error:rowError}=await client.from("kp_product_media").select("id,creator_id,product_id,staging_object_path").eq("id",id).single();
   if(rowError){status.textContent=rowError.message;buttons.forEach(b=>b.disabled=false);return;}
   const {data:blob,error:downloadError}=await client.storage.from("kp-product-media-staging").download(row.staging_object_path);
   if(downloadError){status.textContent="Could not read private staging image: "+downloadError.message;buttons.forEach(b=>b.disabled=false);return;}
   const ext=row.staging_object_path.split(".").pop().toLowerCase();
   publicPath=row.creator_id+"/"+row.product_id+"/"+crypto.randomUUID()+"."+ext;
   const {error:uploadError}=await client.storage.from("kp-product-media").upload(publicPath,blob,{contentType:blob.type,upsert:false});
   if(uploadError){status.textContent="Could not publish image: "+uploadError.message;buttons.forEach(b=>b.disabled=false);return;}
  }
  const {error}=await client.rpc("kp_review_product_media",{p_media_id:id,p_decision:decision,p_public_object_path:publicPath,p_review_note:note||null});
  if(error){
   if(publicPath)await client.storage.from("kp-product-media").remove([publicPath]);
   status.textContent="Review action failed: "+error.message;buttons.forEach(b=>b.disabled=false);return;
  }
  status.textContent=decision==="approved"?"Image approved and copied to public marketplace media.":"Image rejected; it remains private.";
  await load();
 }
 load();
})();