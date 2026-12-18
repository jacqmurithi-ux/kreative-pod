import { createClient } from "npm:@supabase/supabase-js@2";
const cors={"Access-Control-Allow-Origin":Deno.env.get("KP_ALLOWED_ORIGIN")??"https://pod.timauunionfc.co.ke","Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"GET, POST, OPTIONS"};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"content-type":"application/json"}});
export async function handleReconciliation(req:Request){
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(req.method!=="GET"&&req.method!=="POST")return json({error:"Method not allowed"},405);
 const token=(req.headers.get("authorization")??"").replace(/^Bearer\s+/i,"");
 const url=Deno.env.get("SUPABASE_URL")??"";
 const key=Deno.env.get("SUPABASE_ANON_KEY")??Deno.env.get("SUPABASE_PUBLISHABLE_KEY")??"";
 if(!token||!url||!key)return json({error:"Administrator session required"},401);
 const client=createClient(url,key,{global:{headers:{Authorization:"Bearer "+token}},auth:{persistSession:false,autoRefreshToken:false}});
 const {data:user,error:userError}=await client.auth.getUser(token);
 if(userError||!user.user)return json({error:"Invalid administrator session"},401);
 if(req.method==="GET"){
  const status=new URL(req.url).searchParams.get("status");
  const {data,error}=await client.rpc("kp_list_payment_reconciliations",{p_status:status||null});
  if(error)return json({error:error.code==="42501"?"Marketplace administrator access required":"Could not load reconciliation cases"},error.code==="42501"?403:500);
  return json(data);
 }
 const body=await req.json().catch(()=>null);
 if(!body||typeof body.case_id!=="string"||typeof body.action!=="string"||typeof body.note!=="string")return json({error:"Provide case_id, action and note"},400);
 const allowed=["review","authorize_refund","confirm_refund","resolve"];
 if(!allowed.includes(body.action))return json({error:"Unsupported reconciliation action"},400);
 const {data,error}=await client.rpc("kp_reconcile_payment_case",{p_case_id:body.case_id,p_action:body.action,p_note:body.note,p_provider_refund_reference:body.provider_refund_reference??null});
 if(error)return json({error:error.code==="42501"?"Administrator role or separation-of-duties check failed":error.message},error.code==="42501"?403:409);
 return json(data);
}
if(import.meta.main)Deno.serve(handleReconciliation);
