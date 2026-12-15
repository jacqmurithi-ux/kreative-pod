import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const origins = new Set(
  (Deno.env.get("KP_ALLOWED_ORIGINS") || "https://timauunionfc.co.ke,https://www.timauunionfc.co.ke")
    .split(",").map((v) => v.trim()).filter(Boolean),
);
const headers = (origin: string | null) => ({
  ...(origin && origins.has(origin) ? { "Access-Control-Allow-Origin": origin, "Vary": "Origin" } : {}),
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, idempotency-key, x-paystack-signature",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
});
const reply = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), { status, headers: headers(origin) });

const hex = (bytes: ArrayBuffer) =>
  [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const sha256 = async (value: string | Uint8Array) => {
  const bytes = typeof value === "string" ? new TextEncoder().encode(value) : value;
  return hex(await crypto.subtle.digest("SHA-256", new Uint8Array(bytes).buffer as ArrayBuffer));
};
const equalConstantTime = (a: string, b: string) => {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
};
const paystackSignature = async (raw: Uint8Array, secret: string) => {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", key, new Uint8Array(raw).buffer as ArrayBuffer));
};

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !origins.has(origin)) return new Response("Origin not allowed", { status: 403 });
    return new Response("ok", { headers: headers(origin) });
  }
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405, origin);
  if (origin && !origins.has(origin)) return reply({ error: "Origin not allowed" }, 403, origin);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const paystackSecret = Deno.env.get("KP_PAYSTACK_SECRET_KEY");
  const turnstileSecret = Deno.env.get("KP_TURNSTILE_SECRET_KEY");
  const callbackUrl = Deno.env.get("KP_CALLBACK_URL");
  if (!supabaseUrl || !serviceKey || !paystackSecret) {
    return reply({ error: "Marketplace payment service is not configured" }, 503, origin);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const raw = new Uint8Array(await req.arrayBuffer());
  const suppliedSignature = req.headers.get("x-paystack-signature");

  const verifyPaystack = async (reference: string, expectedAmountKes: number) => {
    const response = await fetch(
      "https://api.paystack.co/transaction/verify/" + encodeURIComponent(reference),
      { headers: { Authorization: "Bearer " + paystackSecret } },
    );
    const result = await response.json();
    if (!response.ok || !result.status || !result.data) throw new Error("Payment verification unavailable");
    const data = result.data;
    if (data.status !== "success" || data.reference !== reference || data.currency !== "KES" ||
        !Number.isSafeInteger(Number(data.amount)) || Number(data.amount) !== expectedAmountKes * 100) {
      throw new Error("Payment verification did not match the order");
    }
    return data;
  };

  const finalizeReference = async (reference: string, eventId: string, payloadHash: string) => {
    if (!reference.startsWith("KP_")) throw new Error("Unknown marketplace payment reference");
    const { data: payment, error: paymentError } = await admin
      .from("kp_payments").select("id,order_id,amount_kes,provider_reference")
      .eq("provider_reference", reference).maybeSingle();
    if (paymentError) throw paymentError;
    if (!payment || payment.provider_reference !== reference) throw new Error("Unknown marketplace payment reference");

    const verified = await verifyPaystack(reference, Number(payment.amount_kes));
    const { data, error } = await admin.rpc("kp_record_verified_payment", {
      p_provider_event_id: eventId,
      p_payload_sha256: payloadHash,
      p_provider_reference: reference,
      p_amount_kes: Number(payment.amount_kes),
      p_currency: "KES",
      p_state: "verified",
      p_provider_verified_at: verified.paid_at ? new Date(verified.paid_at).toISOString() : new Date().toISOString(),
    });
    if (error) throw error;
    return data;
  };

  // Paystack webhook: signature over the exact raw request body, then server-side
  // transaction verification before any database finalization.
  if (suppliedSignature) {
    const expected = await paystackSignature(raw, paystackSecret);
    if (!equalConstantTime(expected, suppliedSignature.toLowerCase())) {
      return reply({ error: "Invalid webhook signature" }, 401, origin);
    }
    let event: any;
    try { event = JSON.parse(new TextDecoder().decode(raw)); }
    catch { return reply({ error: "Invalid webhook payload" }, 400, origin); }
    if (event.event !== "charge.success") return reply({ received: true, ignored: true }, 200, origin);
    const reference = String(event.data?.reference || "");
    const eventId = "paystack:" + String(event.data?.id || reference) + ":" + String(event.event);
    try {
      const result = await finalizeReference(reference, eventId, await sha256(raw));
      return reply({ received: true, result }, 200, origin);
    } catch {
      return reply({ error: "Marketplace payment could not be finalized" }, 400, origin);
    }
  }

  let body: any;
  try { body = JSON.parse(new TextDecoder().decode(raw)); }
  catch { return reply({ error: "Invalid request" }, 400, origin); }

  if (body.action === "creator_production_complete") {
    const authorization = req.headers.get("authorization") || "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({ error: "Sign in to update your creator order" }, 401, origin);
    }
    const authClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(authorization.slice(7));
    if (authError || !authData.user) {
      return reply({ error: "Your session could not be verified" }, 401, origin);
    }
    const creatorOrderId = String(body.creator_order_id || "");
    const reason = String(body.reason || "").trim();
    const evidenceReference = body.evidence_reference == null ? null : String(body.evidence_reference).trim();
    if (!/^[0-9a-f-]{36}$/i.test(creatorOrderId) ||
        !reason || reason.length > 500 ||
        (evidenceReference && evidenceReference.length > 500)) {
      return reply({ error: "Invalid production completion details" }, 400, origin);
    }
    const { data: result, error } = await admin.rpc("kp_mark_production_complete", {
      p_creator_order_id: creatorOrderId,
      p_actor_user_id: authData.user.id,
      p_reason: reason,
      p_evidence_reference: evidenceReference,
    });
    if (error) {
      const denied = error.code === "42501";
      return reply({ error: denied ? "You are not authorized to update this creator order" :
        "Production could not be marked complete. Check the order payment and any active holds." },
        denied ? 403 : 409, origin);
    }
    return reply(result, 200, origin);
  }

  if (body.action === "customer_order_history") {
    const authorization = req.headers.get("authorization") || "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({ error: "Sign in to view your orders" }, 401, origin);
    }
    const authClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(authorization.slice(7));
    if (authError || !authData.user) {
      return reply({ error: "Your session could not be verified" }, 401, origin);
    }
    const limit = body.limit === undefined ? 50 : Number(body.limit);
    if (!Number.isInteger(limit) || limit < 1 || limit > 100) {
      return reply({ error: "Invalid order-history limit" }, 400, origin);
    }
    const { data: history, error: historyError } = await authClient.rpc(
      "kp_get_customer_order_history",
      { p_limit: limit },
    );
    if (historyError || !history) {
      return reply({ error: "Customer order history is unavailable" }, 403, origin);
    }
    return reply(history, 200, origin);
  }

  if (body.action === "media_upload_url" || body.action === "media_finalize") {
    const authorization = req.headers.get("authorization") || "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({ error: "Sign in to manage product images" }, 401, origin);
    }
    const authClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(authorization.slice(7));
    if (authError || !authData.user) return reply({ error: "Your session could not be verified" }, 401, origin);
    const userId = authData.user.id;
    const productId = String(body.product_id || "");
    if (!/^[0-9a-f-]{36}$/i.test(productId)) return reply({ error: "Invalid product" }, 400, origin);

    const { data: product, error: productError } = await admin.from("kp_products")
      .select("id,creator_id,status").eq("id",productId).maybeSingle();
    if (productError || !product) return reply({ error: "Product not found" }, 404, origin);
    const { data: membership, error: membershipError } = await admin.from("kp_creator_members")
      .select("creator_id").eq("creator_id",product.creator_id).eq("user_id",userId)
      .eq("status","active").maybeSingle();
    if (membershipError || !membership) return reply({ error: "You cannot manage this product" }, 403, origin);

    if (body.action === "media_upload_url") {
      const mime = String(body.mime_type || "");
      const extensionByMime: Record<string,string> = {
        "image/jpeg":"jpg","image/png":"png","image/webp":"webp",
      };
      if (!extensionByMime[mime]) return reply({ error: "Only JPEG, PNG and WebP images are accepted" }, 400, origin);
      const mediaId = crypto.randomUUID();
      const storagePath = product.creator_id + "/" + product.id + "/" + mediaId + "." + extensionByMime[mime];
      const { data, error } = await admin.storage.from("kp-product-media").createSignedUploadUrl(storagePath);
      if (error || !data?.token) return reply({ error: "Secure upload could not be created" }, 503, origin);
      return reply({ media_id:mediaId, storage_path:storagePath, token:data.token, signed_url:data.signedUrl, bucket:"kp-product-media", max_bytes:8388608, accepted_mime_types:Object.keys(extensionByMime) },200,origin);
    }

    const mediaId = String(body.media_id || "");
    const storagePath = String(body.storage_path || "");
    const altText = String(body.alt_text || "").trim().slice(0,180);
    const sortOrder = Number(body.sort_order ?? 0);
    if (!/^[0-9a-f-]{36}$/i.test(mediaId) ||
        !storagePath.startsWith(product.creator_id + "/" + product.id + "/" + mediaId + ".") ||
        !altText || !Number.isInteger(sortOrder) || sortOrder < 0 || sortOrder > 20) {
      return reply({ error: "Invalid image details" },400,origin);
    }
    const { data: existing } = await admin.from("kp_product_media")
      .select("id,moderation_state").eq("storage_path",storagePath).maybeSingle();
    if (existing) return reply({ media_id:existing.id, moderation_state:existing.moderation_state, replayed:true },200,origin);

    const { data: blob, error: downloadError } = await admin.storage.from("kp-product-media").download(storagePath);
    if (downloadError || !blob) return reply({ error: "Uploaded image could not be verified" },400,origin);
    if (blob.size < 1 || blob.size > 8388608) {
      await admin.storage.from("kp-product-media").remove([storagePath]);
      return reply({ error: "Image must be no larger than 8 MB" },400,origin);
    }
    const bytes = new Uint8Array(await blob.arrayBuffer());
    let detectedMime = "";
    if (bytes.length >= 3 && bytes[0]===0xff && bytes[1]===0xd8 && bytes[2]===0xff) detectedMime = "image/jpeg";
    else if (bytes.length >= 8 && bytes[0]===0x89 && bytes[1]===0x50 && bytes[2]===0x4e && bytes[3]===0x47 && bytes[4]===0x0d && bytes[5]===0x0a && bytes[6]===0x1a && bytes[7]===0x0a) detectedMime = "image/png";
    else if (bytes.length >= 12 && String.fromCharCode(...bytes.slice(0,4))==="RIFF" && String.fromCharCode(...bytes.slice(8,12))==="WEBP") detectedMime = "image/webp";
    if (!detectedMime) {
      await admin.storage.from("kp-product-media").remove([storagePath]);
      return reply({ error: "Unsupported or invalid image file" },400,origin);
    }
    const { data: inserted, error: insertError } = await admin.from("kp_product_media").insert({
      id:mediaId,product_id:product.id,creator_id:product.creator_id,storage_path:storagePath,
      mime_type:detectedMime,byte_size:bytes.length,alt_text:altText,sort_order:sortOrder,
      moderation_state:"pending",uploaded_by:userId,
    }).select("id,moderation_state").single();
    if (insertError || !inserted) return reply({ error: "Image could not be registered for review" },409,origin);
    const { data: preview, error: previewError } = await admin.storage.from("kp-product-media").createSignedUrl(storagePath,900);
    return reply({ media_id:inserted.id,moderation_state:inserted.moderation_state,preview_url:previewError ? null : preview?.signedUrl,preview_expires_in:900 },201,origin);
  }

  if (body.action === "share_create" || body.action === "share_resolve" || body.action === "share_event") {
    const suppliedToken = String(body.share_token || "");
    const tokenHash = suppliedToken ? await sha256(suppliedToken) : "";
    if (body.action === "share_create") {
      const authorization = req.headers.get("authorization") || "";
      const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
      if (!authorization.startsWith("Bearer ") || !anonKey) return reply({error:"Sign in to create a share link"},401,origin);
      const authClient = createClient(supabaseUrl,anonKey,{
        global:{headers:{Authorization:authorization}},
        auth:{persistSession:false,autoRefreshToken:false},
      });
      const {data:authData,error:authError}=await authClient.auth.getUser(authorization.slice(7));
      if(authError || !authData.user) return reply({error:"Your session could not be verified"},401,origin);
      const productId=String(body.product_id || "");
      if(!/^[0-9a-f-]{36}$/i.test(productId)) return reply({error:"Invalid product"},400,origin);
      const {data:product,error:productError}=await admin.from("kp_products")
        .select("id,creator_id,slug,title,status").eq("id",productId).maybeSingle();
      if(productError || !product || product.status!=="published") return reply({error:"Published product not found"},404,origin);
      const {data:membership,error:membershipError}=await admin.from("kp_creator_members")
        .select("creator_id").eq("creator_id",product.creator_id).eq("user_id",authData.user.id)
        .eq("status","active").maybeSingle();
      if(membershipError || !membership) return reply({error:"You cannot share this product"},403,origin);
      const {data:creator,error:creatorError}=await admin.from("kp_creators")
        .select("slug,status").eq("id",product.creator_id).maybeSingle();
      if(creatorError || !creator || creator.status!=="active") return reply({error:"Creator is not active"},404,origin);
      const random=new Uint8Array(32);crypto.getRandomValues(random);
      const token=[...random].map(v=>v.toString(16).padStart(2,"0")).join("");
      const label=String(body.label || "").trim().slice(0,80) || null;
      const {data:link,error:linkError}=await admin.from("kp_product_share_links").insert({
        product_id:product.id,creator_id:product.creator_id,token_sha256:await sha256(token),
        created_by:authData.user.id,label,
      }).select("id").single();
      if(linkError || !link) return reply({error:"Share link could not be created"},503,origin);
      return reply({share_token:token,share_link_id:link.id,creator_slug:creator.slug,product_slug:product.slug},201,origin);
    }
    if (!/^[0-9a-f]{64}$/i.test(suppliedToken)) return reply({error:"Invalid share link"},400,origin);
    const {data:link,error:linkError}=await admin.from("kp_product_share_links")
      .select("id,product_id,creator_id,active,expires_at")
      .eq("token_sha256",tokenHash).eq("active",true).maybeSingle();
    if(linkError || !link || (link.expires_at && Date.parse(link.expires_at)<=Date.now())) {
      return reply({error:"Share link is unavailable"},404,origin);
    }
    const [{data:product,error:productError},{data:creator,error:creatorError}]=await Promise.all([
      admin.from("kp_products").select("id,slug,title,description,price_kes,condition,category_id,status,created_at")
        .eq("id",link.product_id).eq("creator_id",link.creator_id).eq("status","published").maybeSingle(),
      admin.from("kp_creators").select("id,slug,display_name,bio,status")
        .eq("id",link.creator_id).eq("status","active").maybeSingle(),
    ]);
    if(productError || creatorError || !product || !creator) return reply({error:"Shared product is unavailable"},404,origin);
    if(body.action==="share_resolve") {
      return reply({
        share_link_id:link.id,
        creator:{slug:creator.slug,display_name:creator.display_name,name:creator.display_name,bio:creator.bio},
        product:{id:product.id,slug:product.slug,title:product.title,description:product.description,price_kes:Number(product.price_kes),currency:"KES",condition:product.condition,created_at:product.created_at},
      },200,origin);
    }
    const eventType=String(body.event_type || "");
    if(!["share_opened","product_viewed","add_to_cart"].includes(eventType)) {
      return reply({error:"Unsupported public engagement event"},400,origin);
    }
    const eventId=String(body.event_id || "");
    const visitorId=String(body.visitor_id || "");
    if(!/^[0-9a-f-]{36}$/i.test(eventId) || !/^[0-9a-f-]{36}$/i.test(visitorId)) {
      return reply({error:"Valid event and visitor identifiers are required"},400,origin);
    }
    const {error:eventError}=await admin.from("kp_product_engagement_events").insert({
      share_link_id:link.id,product_id:product.id,creator_id:creator.id,event_type:eventType,
      event_key:await sha256(link.id+":"+eventId),visitor_sha256:await sha256(visitorId),
    });
    if(eventError && eventError.code!=="23505") return reply({error:"Engagement could not be recorded"},503,origin);
    return reply({recorded:!eventError,replayed:eventError?.code==="23505"},200,origin);
  }

  if (body.action === "review_list") {
    const productId=String(body.product_id || "");
    const limit=Number(body.limit ?? 10);
    const offset=Number(body.offset ?? 0);
    if(!/^[0-9a-f-]{36}$/i.test(productId) ||
       !Number.isInteger(limit) || limit<1 || limit>30 ||
       !Number.isInteger(offset) || offset<0 || offset>10000) {
      return reply({error:"Invalid review request"},400,origin);
    }
    const {data:rows,error}=await admin.from("kp_product_reviews_public")
      .select("product_id,rating,review_title,review_body,reviewer_label,created_at")
      .eq("product_id",productId)
      .order("created_at",{ascending:false})
      .range(offset,offset+limit-1);
    if(error) return reply({error:"Reviews are temporarily unavailable"},503,origin);
    return reply({reviews:rows || [],limit,offset},200,origin);
  }

  if(body.action==="review_submit" || body.action==="review_moderate") {
    const authorization=req.headers.get("authorization") || "";
    const anonKey=Deno.env.get("SUPABASE_ANON_KEY");
    if(!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({error:"Sign in to continue"},401,origin);
    }
    const authClient=createClient(supabaseUrl,anonKey,{
      global:{headers:{Authorization:authorization}},
      auth:{persistSession:false,autoRefreshToken:false},
    });
    const {data:userData,error:userError}=await authClient.auth.getUser(authorization.slice(7));
    if(userError || !userData.user) return reply({error:"Your session could not be verified"},401,origin);
    const actorId=userData.user.id;

    if(body.action==="review_submit") {
      const orderItemId=String(body.order_item_id || "");
      const rating=Number(body.rating);
      const title=body.review_title == null ? null : String(body.review_title);
      const reviewBody=body.review_body == null ? null : String(body.review_body);
      if(!/^[0-9a-f-]{36}$/i.test(orderItemId) ||
         !Number.isInteger(rating) || rating<1 || rating>5 ||
         (title!==null && title.length>120) || (reviewBody!==null && reviewBody.length>2000)) {
        return reply({error:"Invalid review details"},400,origin);
      }
      const {data,error}=await admin.rpc("kp_submit_verified_product_review",{
        p_actor_user_id:actorId,
        p_order_item_id:orderItemId,
        p_rating:rating,
        p_review_title:title,
        p_review_body:reviewBody,
      });
      if(error) {
        const status=error.code==="42501" ? 403 :
          error.code==="23505" ? 409 :
          error.code==="55000" ? 409 :
          error.code==="P0002" ? 404 : 400;
        const messages:Record<string,string>={
          "42501":"This purchase cannot be reviewed by this account.",
          "23505":"A review has already been submitted for this purchase.",
          "55000":"This purchase is not yet eligible for a review.",
          "P0002":"Eligible purchase line not found.",
        };
        return reply({error:messages[error.code] || "Review could not be submitted"},status,origin);
      }
      return reply({submitted:true,result:data},201,origin);
    }

    const reviewId=String(body.review_id || "");
    const state=String(body.moderation_state || "");
    const reason=body.reason == null ? null : String(body.reason);
    if(!/^[0-9a-f-]{36}$/i.test(reviewId) ||
       !["visible","hidden","flagged"].includes(state) ||
       (reason!==null && reason.length>500)) {
      return reply({error:"Invalid moderation details"},400,origin);
    }
    const {data,error}=await admin.rpc("kp_moderate_product_review",{
      p_actor_user_id:actorId,p_review_id:reviewId,p_state:state,p_reason:reason,
    });
    if(error) return reply({error:"Review moderation was not authorized or the review was not found"},403,origin);
    return reply({moderated:true,result:data},200,origin);
  }

  if (body.action === "catalogue") {
    // Public, privacy-safe read model. The service-role client is used only
    // server-side; response fields are explicitly allow-listed below.
    try {
      const allowedSorts = new Set(["recommended","top_rated","newest","price_asc","price_desc","popular","best_sellers","most_reviewed"]);
      const sort = allowedSorts.has(String(body.sort || "recommended")) ? String(body.sort || "recommended") : "recommended";
      const limit = Math.min(48, Math.max(1, Number.isSafeInteger(Number(body.limit)) ? Number(body.limit) : 18));
      const offset = Math.min(10000, Math.max(0, Number.isSafeInteger(Number(body.offset)) ? Number(body.offset) : 0));
      const creatorSlug = String(body.creator_slug || "").trim().toLowerCase();
      const productSlug = String(body.product_slug || "").trim().toLowerCase();
      const search = String(body.search || "").replace(/[^a-zA-Z0-9 -]/g," ").trim().slice(0, 120);
      const categorySlug = String(body.category || "").trim().toLowerCase();
      const filterCreatorSlug = String(body.creator || "").trim().toLowerCase();
      const minRating = body.min_rating == null ? null : Math.min(5, Math.max(1, Number(body.min_rating)));
      const availability = String(body.availability || "");
      const condition = String(body.condition || "");
      const minPrice = body.min_price_kes == null ? null : Number(body.min_price_kes);
      const maxPrice = body.max_price_kes == null ? null : Number(body.max_price_kes);
      if ((body.limit != null && (!Number.isInteger(Number(body.limit)) || Number(body.limit) < 1 || Number(body.limit) > 48)) ||
          (body.offset != null && (!Number.isInteger(Number(body.offset)) || Number(body.offset) < 0)) ||
          (minRating !== null && (!Number.isFinite(minRating) || minRating < 1 || minRating > 5)) ||
          !["","in_stock","made_to_order"].includes(availability) ||
          !["","new","used","made_to_order"].includes(condition) ||
          (minPrice !== null && (!Number.isSafeInteger(minPrice) || minPrice < 0)) ||
          (maxPrice !== null && (!Number.isSafeInteger(maxPrice) || maxPrice < 0)) ||
          (minPrice !== null && maxPrice !== null && minPrice > maxPrice)) {
        return reply({ error: "Invalid catalogue filters" }, 400, origin);
      }

      const { data: creatorRows, error: creatorError } = await admin
        .from("kp_creators").select("id,slug,display_name,bio,status")
        .eq("status","active").order("display_name").limit(500);
      if (creatorError) throw creatorError;
      const creators = creatorRows || [];
      if (!creators.length) return reply({products:[],total:0,has_more:false,entry_creator:null,focused_product:null,creators:[],categories:[],sort},200,origin);
      const creatorById = new Map(creators.map((c: any) => [c.id,c]));
      const creatorBySlug = new Map(creators.map((c: any) => [c.slug,c]));
      const requestedCreator = creatorSlug ? creatorBySlug.get(creatorSlug) : null;
      if (creatorSlug && !requestedCreator) return reply({ error: "Creator or product not found" }, 404, origin);

      let focused: any = null;
      if (productSlug) {
        if (!requestedCreator) return reply({ error: "Creator or product not found" }, 404, origin);
        const { data, error } = await admin.from("kp_products")
          .select("id,creator_id,category_id,title,slug,description,price_kes,currency,status,condition,created_at")
          .eq("creator_id", requestedCreator.id).eq("slug",productSlug)
          .eq("status","published").maybeSingle();
        if (error) throw error;
        if (!data) return reply({ error: "Creator or product not found" }, 404, origin);
        focused = data;
      }

      let productQuery = admin.from("kp_products")
        .select("id,creator_id,category_id,title,slug,description,price_kes,currency,status,condition,created_at")
        .eq("status","published").in("creator_id",creators.map((c: any) => c.id))
        .order("created_at",{ascending:false}).limit(500);
      const { data: productRows, error: productError } = await productQuery;
      if (productError) throw productError;
      let rows = productRows || [];

      const { data: categoryRows, error: categoryError } = await admin
        .from("kp_categories").select("id,name,slug,active").eq("active",true).order("sort_order");
      if (categoryError) throw categoryError;
      const categories = categoryRows || [];
      const categoryById = new Map(categories.map((c: any) => [c.id,c]));
      if (categorySlug) {
        const category = categories.find((c: any) => c.slug === categorySlug);
        rows = category ? rows.filter((p: any) => p.category_id === category.id) : [];
      }
      if (search) {
        const term = search.toLocaleLowerCase();
        rows = rows.filter((p: any) => {
          const creator: any = creatorById.get(p.creator_id);
          const category: any = categoryById.get(p.category_id);
          return [p.title,p.description,creator?.display_name,category?.name]
            .some(value => String(value || "").toLocaleLowerCase().includes(term));
        });
      }
      if (filterCreatorSlug) {
        const selected = creatorBySlug.get(filterCreatorSlug);
        rows = selected ? rows.filter((p: any) => p.creator_id === selected.id) : [];
      }
      if (condition) rows = rows.filter((p: any) => p.condition === condition);
      if (minPrice !== null) rows = rows.filter((p: any) => Number(p.price_kes) >= minPrice);
      if (maxPrice !== null) rows = rows.filter((p: any) => Number(p.price_kes) <= maxPrice);
      if (availability === "made_to_order") rows = rows.filter((p: any) => p.condition === "made_to_order");

      const productIds = [...new Set([...rows.map((p: any) => p.id), ...(focused ? [focused.id] : [])])];
      const { data: variantRows, error: variantError } = productIds.length
        ? await admin.from("kp_product_variants")
            .select("id,product_id,sku,size_label,color_label,attributes,price_override_kes")
            .in("product_id",productIds)
        : { data:[], error:null };
      if (variantError) throw variantError;
      const variantIds = (variantRows || []).map((v: any) => v.id);
      const [{ data: inventoryRows, error: inventoryError }, { data: ratingRows, error: ratingError }, { data: metricRows, error: metricError }] = await Promise.all([
        variantIds.length ? admin.from("kp_variant_inventory").select("variant_id,quantity_on_hand,quantity_reserved").in("variant_id",variantIds) : Promise.resolve({data:[],error:null}),
        productIds.length ? admin.from("kp_product_rating_summary").select("product_id,rating_count,average_rating").in("product_id",productIds) : Promise.resolve({data:[],error:null}),
        productIds.length ? admin.from("kp_product_discovery_metrics").select("product_id,engaged_visitors_7d,engaged_visitors_30d,cart_visitors_30d,net_units_7d,net_units_30d,net_orders_30d,net_units_all_time,popularity_score_30d").in("product_id",productIds) : Promise.resolve({data:[],error:null}),
      ]);
      if (inventoryError) throw inventoryError;
      if (ratingError) throw ratingError;
      if (metricError) throw metricError;
      const inventoryByVariant = new Map((inventoryRows || []).map((v: any) => [v.variant_id,v]));
      const variantsByProduct = new Map<string,any[]>();
      for (const variant of (variantRows || [])) {
        const stock: any = inventoryByVariant.get(variant.id);
        const unallocated = variant.attributes?.legacy_stock_unallocated === true;
        const available = Math.max(0,Number(stock?.quantity_on_hand || 0)-Number(stock?.quantity_reserved || 0));
        const list = variantsByProduct.get(variant.product_id) || [];
        list.push({
          id:variant.id,sku:variant.sku,size_label:variant.size_label,color_label:variant.color_label,
          attributes:variant.attributes || {},
          price_kes:variant.price_override_kes == null ? null : Number(variant.price_override_kes),
          available_quantity:unallocated ? 0 : available,
          in_stock:!unallocated && available>0,
          requires_stock_allocation:unallocated,
        });
        variantsByProduct.set(variant.product_id,list);
      }
      for (const list of variantsByProduct.values()) list.sort((a: any,b: any)=>String(a.sku||a.id).localeCompare(String(b.sku||b.id)));
      const ratingById = new Map((ratingRows || []).map((v: any) => [v.product_id,v]));
      const metricsById = new Map((metricRows || []).map((v: any) => [v.product_id,v]));
      const { data: mediaRows, error: mediaError } = productIds.length
        ? await admin.from("kp_product_media").select("product_id,storage_path,alt_text,is_primary,sort_order")
            .in("product_id",productIds).eq("moderation_state","approved")
            .order("is_primary",{ascending:false}).order("sort_order",{ascending:true})
        : { data:[], error:null };
      if (mediaError) throw mediaError;
      const imageByProduct = new Map<string,any>();
      for (const media of (mediaRows || [])) {
        if (!imageByProduct.has(media.product_id)) {
          const { data: signedImage } = await admin.storage.from("kp-product-media").createSignedUrl(media.storage_path,3600);
          imageByProduct.set(media.product_id,{url:signedImage?.signedUrl || null,alt:media.alt_text});
        }
      }
      let products = rows.map((p: any) => {
        const creator: any = creatorById.get(p.creator_id);
        const category: any = categoryById.get(p.category_id);
        const productVariants = variantsByProduct.get(p.id) || [];
        const rating: any = ratingById.get(p.id);
        const metrics: any = metricsById.get(p.id);
        const quantityAvailable = productVariants.reduce((sum: number,v: any)=>sum+Number(v.available_quantity||0),0);
        return {
          id:p.id, slug:p.slug, title:p.title, description:p.description,
          price_kes:Number(p.price_kes), currency:"KES", condition:p.condition,
          variants:productVariants,
          creator_slug:creator?.slug, creator_name:creator?.display_name,
          category_name:category?.name || null, category_slug:category?.slug || null,
          rating_count:Number(rating?.rating_count || 0),
          average_rating:rating?.average_rating == null ? null : Number(rating.average_rating),
          engaged_visitors_7d:Number(metrics?.engaged_visitors_7d || 0),
          engaged_visitors_30d:Number(metrics?.engaged_visitors_30d || 0),
          cart_visitors_30d:Number(metrics?.cart_visitors_30d || 0),
          net_units_7d:Number(metrics?.net_units_7d || 0),
          net_units_30d:Number(metrics?.net_units_30d || 0),
          net_orders_30d:Number(metrics?.net_orders_30d || 0),
          net_units_all_time:Number(metrics?.net_units_all_time || 0),
          popularity_score_30d:Number(metrics?.popularity_score_30d || 0),
          available_quantity:quantityAvailable,
          in_stock:quantityAvailable > 0,
          image_url:imageByProduct.get(p.id)?.url || null,
          image_alt:imageByProduct.get(p.id)?.alt || p.title,
          created_at:p.created_at,
        };
      });
      if (availability === "in_stock") products = products.filter((p: any) => p.in_stock);
      if (minRating !== null) products = products.filter((p: any) => p.average_rating !== null && p.average_rating >= minRating);
      if (sort === "price_asc") products.sort((a: any,b: any) => a.price_kes-b.price_kes);
      else if (sort === "price_desc") products.sort((a: any,b: any) => b.price_kes-a.price_kes);
      else if (sort === "newest") products.sort((a: any,b: any) => Date.parse(b.created_at)-Date.parse(a.created_at));
      else if (sort === "most_reviewed") products.sort((a: any,b: any) => b.rating_count-a.rating_count);
      else if (sort === "best_sellers") products.sort((a: any,b: any) =>
        b.net_units_30d-a.net_units_30d || b.net_orders_30d-a.net_orders_30d ||
        b.net_units_all_time-a.net_units_all_time || Date.parse(b.created_at)-Date.parse(a.created_at));
      else if (sort === "popular") products.sort((a: any,b: any) =>
        b.popularity_score_30d-a.popularity_score_30d || b.net_orders_30d-a.net_orders_30d ||
        b.net_units_all_time-a.net_units_all_time || Date.parse(b.created_at)-Date.parse(a.created_at));
      else if (sort === "top_rated" || sort === "recommended") {
        // Conservative Bayesian mean; no fabricated sales/popularity counters.
        const priorMean = 3.8, priorWeight = 5;
        products.sort((a: any,b: any) => {
          const score = (p: any) => ((p.average_rating || priorMean)*p.rating_count + priorMean*priorWeight)/(p.rating_count+priorWeight);
          return score(b)-score(a);
        });
      }
      if (focused) {
        const focusIndex = products.findIndex((p: any) => p.id === focused.id);
        if (focusIndex >= 0) products.splice(focusIndex,1);
      }
      if (requestedCreator) {
        products.sort((a: any,b: any) => Number(b.creator_slug === requestedCreator.slug)-Number(a.creator_slug === requestedCreator.slug));
      }
      const total = products.length + (focused ? 1 : 0);
      const pageOffset = Math.max(0, offset - (focused ? 1 : 0));
      const page = products.slice(pageOffset,pageOffset+limit);
      const focusRating: any = focused ? ratingById.get(focused.id) : null;
      const focusInventory: any = focused ? inventoryById.get(focused.id) : null;
      const focusMetrics: any = focused ? metricsById.get(focused.id) : null;
      const focusedDto = focused ? {
        id:focused.id,slug:focused.slug,title:focused.title,description:focused.description,
        price_kes:Number(focused.price_kes),currency:"KES",condition:focused.condition,
        creator_slug:requestedCreator.slug,creator_name:requestedCreator.display_name,
        category_name:categoryById.get(focused.category_id)?.name || null,
        rating_count:Number(focusRating?.rating_count || 0),
        average_rating:focusRating?.average_rating == null ? null : Number(focusRating.average_rating),
        engaged_visitors_7d:Number(focusMetrics?.engaged_visitors_7d || 0),
        engaged_visitors_30d:Number(focusMetrics?.engaged_visitors_30d || 0),
        cart_visitors_30d:Number(focusMetrics?.cart_visitors_30d || 0),
        net_units_7d:Number(focusMetrics?.net_units_7d || 0),
        net_units_30d:Number(focusMetrics?.net_units_30d || 0),
        net_orders_30d:Number(focusMetrics?.net_orders_30d || 0),
        net_units_all_time:Number(focusMetrics?.net_units_all_time || 0),
        popularity_score_30d:Number(focusMetrics?.popularity_score_30d || 0),
        available_quantity:Math.max(0,Number(focusInventory?.quantity_on_hand || 0)-Number(focusInventory?.quantity_reserved || 0)),
        in_stock:Math.max(0,Number(focusInventory?.quantity_on_hand || 0)-Number(focusInventory?.quantity_reserved || 0)) > 0,
        image_url:imageByProduct.get(focused.id)?.url || null,
        image_alt:imageByProduct.get(focused.id)?.alt || focused.title,
        created_at:focused.created_at,
      } : null;
      const orderedPage = focusedDto && offset === 0 ? [focusedDto,...page].slice(0,limit) : page;
      const safeCreators = creators.map((c: any) => ({
        slug:c.slug,display_name:c.display_name,bio:c.bio,
        product_count:rows.filter((p: any) => p.creator_id === c.id).length,
      }));
      const safeFocused = focused ? {
        id:focused.id,slug:focused.slug,title:focused.title,description:focused.description,
        price_kes:Number(focused.price_kes),currency:"KES",
        creator_slug:requestedCreator.slug,creator_name:requestedCreator.display_name,
        category_name:categoryById.get(focused.category_id)?.name || null,
      } : null;
      return reply({
        products:orderedPage, total, has_more:offset+orderedPage.length<total,
        entry_creator:requestedCreator ? {slug:requestedCreator.slug,display_name:requestedCreator.display_name,bio:requestedCreator.bio} : null,
        focused_product:safeFocused,
        creators:safeCreators,
        categories:categories.map((c: any) => ({slug:c.slug,name:c.name})),
        sort,
      },200,origin);
    } catch {
      return reply({ error: "Catalogue is temporarily unavailable" }, 503, origin);
    }
  }

  if (body.action === "verify") {
    try {
      const reference = String(body.reference || "");
      const result = await finalizeReference(reference, "return:" + reference, await sha256(raw));
      return reply({ verified: true, result }, 200, origin);
    } catch {
      return reply({ error: "Payment is not verified yet" }, 400, origin);
    }
  }

  if (body.action === "production_complete") {
    const authorization = req.headers.get("authorization") || "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    if (!authorization.startsWith("Bearer ") || !anonKey) {
      return reply({ error: "Sign in to update production status" }, 401, origin);
    }
    const authClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userError } = await authClient.auth.getUser(authorization.slice(7));
    if (userError || !userData.user) {
      return reply({ error: "Your session could not be verified" }, 401, origin);
    }
    const creatorOrderId = String(body.creator_order_id || "");
    const reason = String(body.reason || "").trim();
    const evidenceReference = body.evidence_reference == null ? null : String(body.evidence_reference);
    if (!/^[0-9a-f-]{36}$/i.test(creatorOrderId) || !reason || reason.length > 500 ||
        (evidenceReference !== null && evidenceReference.length > 500)) {
      return reply({ error: "Invalid production completion details" }, 400, origin);
    }
    const { data, error } = await admin.rpc("kp_mark_production_complete", {
      p_creator_order_id: creatorOrderId,
      p_actor_user_id: userData.user.id,
      p_reason: reason,
      p_evidence_reference: evidenceReference,
    });
    if (error) {
      return reply({ error: "Production completion could not be recorded" }, 409, origin);
    }
    return reply({ production_completed: true, result: data }, 200, origin);
  }

  if (body.action !== "initialize") return reply({ error: "Unsupported action" }, 400, origin);
  if (!turnstileSecret || !callbackUrl) {
    return reply({ error: "Marketplace checkout protection or callback URL is not configured" }, 503, origin);
  }

  try {
    const captchaToken = String(body.captcha_token || "");
    if (!captchaToken) return reply({ error: "Complete the security check" }, 400, origin);
    const captcha = new URLSearchParams({ secret: turnstileSecret, response: captchaToken });
    const forwardedFor = req.headers.get("cf-connecting-ip") || req.headers.get("x-forwarded-for");
    if (forwardedFor) captcha.set("remoteip", forwardedFor.split(",")[0].trim());
    const captchaResponse = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: captcha,
    });
    const captchaResult = await captchaResponse.json();
    if (!captchaResponse.ok || captchaResult.success !== true) {
      return reply({ error: "Security check failed. Please try again." }, 400, origin);
    }

    if (!Array.isArray(body.items) || body.items.length < 1 || body.items.length > 50) {
      return reply({ error: "Invalid checkout items" }, 400, origin);
    }
    const items = body.items.map((item: any) => ({
      product_id: String(item.product_id || ""),
      variant_id: String(item.variant_id || ""),
      quantity: Number(item.quantity),
      share_token: item.share_token == null || item.share_token === "" ? null : String(item.share_token),
    }));
    if (items.some((item: any) => !/^[0-9a-f-]{36}$/i.test(item.product_id) ||
        !/^[0-9a-f-]{36}$/i.test(item.variant_id) ||
        !Number.isSafeInteger(item.quantity) || item.quantity < 1 || item.quantity > 100 ||
        (item.share_token !== null && !/^[0-9a-f]{64}$/i.test(item.share_token)))) {
      return reply({ error: "Invalid product, variant or quantity" }, 400, origin);
    }
    items.sort((a: any, b: any) => a.variant_id.localeCompare(b.variant_id));

    const email = String(body.customer_email || "").trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
      return reply({ error: "A valid customer email is required" }, 400, origin);
    }
    const idempotencyKey = String(req.headers.get("idempotency-key") || body.idempotency_key || "");
    if (!idempotencyKey || idempotencyKey.length > 200) {
      return reply({ error: "A valid idempotency key is required" }, 400, origin);
    }

    let customerUserId: string | null = null;
    const authorization = req.headers.get("authorization") || "";
    if (authorization.startsWith("Bearer ")) {
      const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
      if (!anonKey) return reply({ error: "Authentication verification is unavailable" }, 503, origin);
      const authClient = createClient(supabaseUrl, anonKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      });
      const { data: userData, error: userError } = await authClient.auth.getUser(authorization.slice(7));
      if (userError || !userData.user?.email || userData.user.email.toLowerCase() !== email) {
        return reply({ error: "Sign-in email must match the checkout email" }, 401, origin);
      }
      customerUserId = userData.user.id;
    }

    await admin.rpc("kp_expire_inventory_reservations", { p_now: new Date().toISOString() });
    const requestCanonical = JSON.stringify({ items, email, customer_user_id: customerUserId });
    const scopeHash = await sha256(customerUserId || email);
    const requestHash = await sha256(requestCanonical);
    const { data: checkout, error: checkoutError } = await admin.rpc("kp_create_checkout", {
      p_items: items.map((item: any) => ({ product_id:item.product_id,variant_id:item.variant_id,quantity:item.quantity })),
      p_customer_user_id: customerUserId,
      p_customer_email: email,
      p_scope_sha256: scopeHash,
      p_idempotency_key: idempotencyKey,
      p_request_sha256: requestHash,
    });
    if (checkoutError || !checkout?.order_id) throw new Error("Checkout could not be created");

    const orderId = String(checkout.order_id);
    const { error: attributionError } = await admin.rpc("kp_attach_checkout_share_attribution", {
      p_order_id: orderId,
      p_items: items.map((item: any) => ({ product_id: item.product_id, share_token: item.share_token })),
    });
    if (attributionError) throw new Error("Checkout attribution could not be applied");
    const [{ data: payment, error: paymentError }, { data: order, error: orderError }] = await Promise.all([
      admin.from("kp_payments").select("provider_reference,amount_kes").eq("order_id", orderId).single(),
      admin.from("kp_orders").select("order_number").eq("id", orderId).single(),
    ]);
    if (paymentError || orderError || !payment || !order) throw new Error("Checkout details unavailable");

    const initializedResponse = await fetch("https://api.paystack.co/transaction/initialize", {
      method: "POST",
      headers: { Authorization: "Bearer " + paystackSecret, "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        amount: Number(payment.amount_kes) * 100,
        currency: "KES",
        reference: payment.provider_reference,
        callback_url: callbackUrl,
        metadata: {
          type: "kreative_pod_marketplace",
          order_id: orderId,
          order_number: order.order_number,
        },
      }),
    });
    const initialized = await initializedResponse.json();
    if (!initializedResponse.ok || initialized.status !== true || !initialized.data?.authorization_url) {
      throw new Error("Payment initialization failed");
    }
    return reply({
      authorization_url: initialized.data.authorization_url,
      reference: payment.provider_reference,
      order_number: order.order_number,
      replayed: checkout.replayed === true,
    }, 200, origin);
  } catch {
    return reply({ error: "Checkout could not be started. Please retry safely." }, 400, origin);
  }
});
