import { createClient } from "npm:@supabase/supabase-js@2";

const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"content-type":"application/json"}});
function safeEqual(a:string,b:string){if(a.length!==b.length)return false;let d=0;for(let i=0;i<a.length;i++)d|=a.charCodeAt(i)^b.charCodeAt(i);return d===0;}
export async function handleAlertDelivery(req:Request){
 if(req.method==="OPTIONS")return new Response("ok");
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 const secret=Deno.env.get("KP_ALERT_JOB_SECRET")??"";
 const supplied=(req.headers.get("authorization")??"").replace(/^Bearer\s+/i,"");
 if(!secret||!safeEqual(secret,supplied))return json({error:"Unauthorized"},401);
 const url=Deno.env.get("SUPABASE_URL")??"";
 const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??Deno.env.get("SUPABASE_SECRET_KEY")??"";
 const receiver=Deno.env.get("KP_OPS_ALERT_WEBHOOK_URL")??"";
 const receiverSecret=Deno.env.get("KP_OPS_ALERT_WEBHOOK_SECRET")??"";
 if(!url||!key||!receiver)return json({error:"Alert delivery is not configured"},503);
 const admin=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:alert,error:claimError}=await admin.rpc("kp_ops_alert_claim",{p_lease_seconds:45});
 if(claimError)return json({error:"Could not claim alert"},503);
 if(!alert)return json({status:"empty"});
 try{
  const response=await fetch(receiver,{method:"POST",headers:{"content-type":"application/json",...(receiverSecret?{authorization:"Bearer "+receiverSecret}:{})},body:JSON.stringify({event:alert.event,severity:alert.severity,environment:alert.environment,summary:alert.summary,attributes:alert.attributes,dedupe_key:alert.dedupe_key}),signal:AbortSignal.timeout(10000)});
  if(!response.ok)throw new Error("receiver_http_"+response.status);
  const {error:completeError}=await admin.rpc("kp_ops_alert_complete",{p_id:alert.id,p_token:alert.lease_token});
  if(completeError)throw new Error("alert_ack_failed");
  return json({status:"delivered",alert_id:alert.id});
 }catch(error){
  console.error("alert delivery failed",error);
  const code=String(error instanceof Error?error.message:"receiver_unavailable").replace(/[^a-zA-Z0-9_:-]/g,"_").slice(0,40);
  const {error:retryError}=await admin.rpc("kp_ops_alert_retry",{p_id:alert.id,p_token:alert.lease_token,p_error_code:code});
  if(retryError)return json({error:"Delivery failed and retry state could not be saved"},503);
  return json({status:"retry_scheduled",alert_id:alert.id},503);
 }
}
if(import.meta.main)Deno.serve(handleAlertDelivery);
