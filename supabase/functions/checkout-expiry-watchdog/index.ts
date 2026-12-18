import { createClient } from "npm:@supabase/supabase-js@2";
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"content-type":"application/json"}});
function equal(a:string,b:string){if(a.length!==b.length)return false;let d=0;for(let i=0;i<a.length;i++)d|=a.charCodeAt(i)^b.charCodeAt(i);return d===0;}
export async function handleExpiryWatchdog(req:Request){
 if(req.method==="OPTIONS")return new Response("ok");
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 const expected=Deno.env.get("KP_EXPIRY_WATCHDOG_SECRET")??"";
 const received=(req.headers.get("authorization")??"").replace(/^Bearer\s+/i,"");
 if(!expected||!equal(expected,received))return json({error:"Unauthorized"},401);
 const url=Deno.env.get("SUPABASE_URL")??"";
 const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??Deno.env.get("SUPABASE_SECRET_KEY")??"";
 if(!url||!key)return json({error:"Watchdog is not configured"},503);
 const client=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data,error}=await client.rpc("kp_expiry_check_health",{p_stale_minutes:20,p_environment:(Deno.env.get("KP_ENVIRONMENT")??"UNLABELLED").slice(0,40)});
 if(error){console.error("expiry watchdog failed",error.message);return json({error:"Watchdog check failed"},503);}
 return json({status:"checked",health:data});
}
if(import.meta.main)Deno.serve(handleExpiryWatchdog);
