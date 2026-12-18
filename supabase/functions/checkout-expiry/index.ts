import { createClient } from "npm:@supabase/supabase-js@2";

const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"content-type":"application/json"}});
function safeEqual(a:string,b:string){if(a.length!==b.length)return false;let d=0;for(let i=0;i<a.length;i++)d|=a.charCodeAt(i)^b.charCodeAt(i);return d===0;}
export async function handleExpiry(req:Request){
 if(req.method==="OPTIONS")return new Response("ok");
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 const secret=Deno.env.get("KP_EXPIRY_JOB_SECRET")??"";
 const supplied=(req.headers.get("authorization")??"").replace(/^Bearer\s+/i,"");
 if(!secret||!safeEqual(secret,supplied))return json({error:"Unauthorized"},401);
 const url=Deno.env.get("SUPABASE_URL")??"";
 const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??Deno.env.get("SUPABASE_SECRET_KEY")??"";
 if(!url||!key)return json({error:"Scheduler is not configured"},503);
 const body=await req.json().catch(()=>({}));
 const runKey=String(body?.run_key??"");
 if(!/^[A-Za-z0-9:_-]{8,160}$/.test(runKey))return json({error:"A unique run_key is required"},400);
 const admin=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:lease,error:beginError}=await admin.rpc("kp_expiry_scheduler_begin",{p_run_key:runKey});
 if(beginError)return json({error:"Could not acquire scheduler lease"},503);
 if(!lease)return json({status:"already_running"});
 try{
  const {data:expired,error}=await admin.rpc("kp_expire_unpaid_checkouts",{p_limit:100});
  if(error)throw error;
  const count=Number(expired??0);
  const {error:finishError}=await admin.rpc("kp_expiry_scheduler_finish",{p_id:lease.id,p_token:lease.lease_token,p_ok:true,p_expired:count,p_error_code:null});
  if(finishError)throw finishError;
  return json({status:"succeeded",expired_count:count,run_id:lease.id});
 }catch(error){
  console.error("expiry run failed",error);
  await admin.rpc("kp_expiry_scheduler_finish",{p_id:lease.id,p_token:lease.lease_token,p_ok:false,p_expired:0,p_error_code:"expiry_run_failed"});
  await admin.rpc("kp_enqueue_ops_alert",{p_dedupe_key:"expiry_scheduler_failed:"+runKey,p_event:"expiry_scheduler_failed",p_severity:"critical",p_environment:(Deno.env.get("KP_ENVIRONMENT")??"UNLABELLED").slice(0,40),p_summary:"Marketplace checkout expiry scheduler failed.",p_attributes:{run_key:runKey}});
  return json({error:"Expiry run failed"},503);
 }
}
if(import.meta.main)Deno.serve(handleExpiry);
