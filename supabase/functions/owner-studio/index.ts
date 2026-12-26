// Owner Studio boundary. No service-role or GitHub token leaves this function.
// Both auth.getUser and current approved owner profile are checked for every call.
import { createClient } from "npm:@supabase/supabase-js@2";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {status,headers:{...cors,"Content-Type":"application/json"}});
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const repo = "BlessingMusona/cuemap";
const api = "https://api.github.com/repos/" + repo;
const web = "https://github.com/" + repo;
const allowedPlatforms = new Set(["all","android","linux","windows","web"]);
const hex = (bytes: Uint8Array) => Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
const hash = async (value: string) => hex(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value))));
const short = (v: unknown, max=180) => typeof v==="string" ? v.slice(0,max) : "";
const offsetOf = (v:unknown) => typeof v==="number"&&Number.isInteger(v) ? Math.max(0,Math.min(100000,v)) : 0;
class StudioError extends Error {
  status: number;
  constructor(status:number,message:string){super(message); this.status=status;}
}
function ghRun(r:any) {
  const id=Number(r.id);
  return {id,name:short(r.name),title:short(r.display_title),branch:short(r.head_branch),
    status:short(r.status),conclusion:short(r.conclusion),created_at:short(r.created_at),
    updated_at:short(r.updated_at),sha:short(r.head_sha,12),url:web+"/actions/runs/"+id};
}
function ghJob(j:any) {
  const id=Number(j.id),runId=Number(j.run_id);
  return {id,name:short(j.name),status:short(j.status),conclusion:short(j.conclusion),
    url:web+"/actions/runs/"+runId+"/job/"+id,
    steps:(Array.isArray(j.steps)?j.steps:[]).slice(0,60).map((s:any)=>({
      name:short(s.name),status:short(s.status),conclusion:short(s.conclusion),
    }))};
}
async function github(token:string,path:string,body?:Record<string,unknown>) {
  const res=await fetch(api+path,{method:body?"POST":"GET",
    headers:{"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json",
      "X-GitHub-Api-Version":"2022-11-28","Content-Type":"application/json","User-Agent":"CueMap-Pro-Owner-Studio"},
    body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(12000),redirect:"error"});
  if(!res.ok) throw new StudioError(res.status===404?409:502,
    res.status===404?"Workflow unavailable. Check the default branch and GitHub token access."
    :res.status===403||res.status===401?"GitHub integration permission denied or rate limited."
    :"GitHub request failed ("+res.status+").");
  if(body||res.status===204)return {};
  return await res.json();
}
async function recentRuns(token:string,workflow:string,branch:string) {
  const r=await github(token,"/actions/workflows/"+workflow+"/runs?branch="+branch+"&per_page=8");
  return (Array.isArray(r.workflow_runs)?r.workflow_runs:[]).slice(0,8).map(ghRun);
}
Deno.serve(async(req:Request)=>{
  if(req.method==="OPTIONS") return new Response(null,{status:204,headers:cors});
  if(req.method!=="POST")return reply(405,{error:"Method not allowed."});
  const auth=req.headers.get("Authorization");
  if(!auth?.startsWith("Bearer "))return reply(401,{error:"Sign in first."});
  const url=Deno.env.get("SUPABASE_URL"),anon=Deno.env.get("SUPABASE_ANON_KEY"),service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!url||!anon||!service)return reply(503,{error:"Owner Studio backend is not configured."});
  const authOpts={persistSession:false,autoRefreshToken:false,detectSessionInUrl:false};
  const scoped=createClient(url,anon,{global:{headers:{Authorization:auth}},auth:authOpts});
  const admin=createClient(url,service,{auth:authOpts});
  try{
    const verified=await scoped.auth.getUser(auth.slice(7));
    const user=verified.data.user;
    if(verified.error||!user)return reply(401,{error:"Sign in again."});
    const {data:profile,error:profileError}=await admin.from("profiles").select("id,is_owner,status").eq("id",user.id).maybeSingle();
    if(profileError||!profile||profile.is_owner!==true||profile.status!=="approved")return reply(403,{error:"Approved platform owner access required."});
    const owner=user.id;
    let b:any;
    try { b=await req.json(); } catch {return reply(400,{error:"Invalid request."});}
    if(!b||typeof b!=="object"||Array.isArray(b))return reply(400,{error:"Invalid request."});
    const action=short(b.action,60);
    const getConfig=async()=>{
      let result=await admin.from("cuemap_owner_config").select("lock_enabled,lock_minutes").eq("owner_id",owner).maybeSingle();
      if(result.error)throw new StudioError(503,"Install the Owner Studio SQL migration.");
      if(!result.data){
        const insert=await admin.from("cuemap_owner_config").upsert({owner_id:owner},{onConflict:"owner_id",ignoreDuplicates:true});
        if(insert.error)throw new StudioError(503,"Owner Studio settings unavailable.");
        result=await admin.from("cuemap_owner_config").select("lock_enabled,lock_minutes").eq("owner_id",owner).maybeSingle();
      }
      if(result.error||!result.data)throw new StudioError(503,"Owner Studio settings unavailable.");
      return result.data;
    };
    const audit=async(action:string,target="")=>{
      const r=await admin.from("cuemap_studio_audit").insert({actor:owner,action,target:target.slice(0,160)});
      if(r.error)console.error("Owner Studio audit write failed",action);
    };
    const config=await getConfig();
    const token=Deno.env.get("CUEMAP_GITHUB_TOKEN")?.trim()||"";
    const writes=!!token&&Deno.env.get("CUEMAP_ENABLE_DEPLOYMENTS")==="true";
    const settings={lock_enabled:config.lock_enabled,lock_minutes:config.lock_minutes,github_configured:!!token,deployments_enabled:writes};
    if(action==="status")return reply(200,{settings});
    if(action==="unlock"){
      if(!config.lock_enabled)return reply(200,{settings,unlock_token:null,expires_at:null});
      if(typeof b.password!=="string"||b.password.length<1||b.password.length>1024||!user.email)return reply(400,{error:"Enter your account password."});
      const limit=await admin.rpc("cuemap_studio_allow_attempt",{p_owner:owner});
      if(limit.error||limit.data!==true)return reply(429,{error:"Too many verification attempts. Try again in 15 minutes."});
      const reauth=createClient(url,anon,{auth:authOpts});
      const attempt=await reauth.auth.signInWithPassword({email:user.email,password:b.password});
      if(attempt.error||attempt.data.user?.id!==owner)return reply(403,{error:"Verification failed."});
      // Revoke only the temporary verification session, never the active app session.
      try{await reauth.auth.signOut({scope:"local"});}catch{}
      const raw=hex(crypto.getRandomValues(new Uint8Array(32)));
      const expires=new Date(Date.now()+Number(config.lock_minutes)*60000).toISOString();
      const save=await admin.from("cuemap_owner_unlock").upsert({owner_id:owner,token_hash:await hash(raw),expires_at:expires},{onConflict:"owner_id"});
      if(save.error)throw new StudioError(503,"Could not open Owner Studio.");
      await audit("studio_unlocked");
      return reply(200,{settings,unlock_token:raw,expires_at:expires});
    }
    const raw=typeof b.unlock_token==="string"?b.unlock_token:"";
    if(action==="lock"){
      if(raw.match(/^[a-f0-9]{64}$/)){
        const revoked=await admin.from("cuemap_owner_unlock").delete().eq("owner_id",owner).eq("token_hash",await hash(raw));
        if(revoked.error)throw new StudioError(503,"Could not revoke verification session.");
        await audit("studio_locked");
      }
      return reply(200,{ok:true});
    }
    if(config.lock_enabled){
      if(!/^[a-f0-9]{64}$/.test(raw))return reply(423,{error:"Owner Studio is locked."});
      const u=await admin.from("cuemap_owner_unlock").select("expires_at").eq("owner_id",owner)
        .eq("token_hash",await hash(raw)).gt("expires_at",new Date().toISOString()).maybeSingle();
      if(u.error||!u.data)return reply(423,{error:"Verification expired. Unlock Owner Studio."});
    }
    if(action==="set_lock"){
      if(typeof b.enabled!=="boolean"||![5,10,30].includes(b.minutes))return reply(400,{error:"Invalid lock configuration."});
      const r=await admin.from("cuemap_owner_config").update({lock_enabled:b.enabled,lock_minutes:b.minutes,updated_at:new Date().toISOString()}).eq("owner_id",owner);
      if(r.error)throw new StudioError(503,"Could not save lock settings.");
      await admin.from("cuemap_owner_unlock").delete().eq("owner_id",owner);
      await audit("studio_lock_settings_changed",b.enabled?"enabled":"disabled");
      return reply(200,{ok:true});
    }
    // Use exact server-side counts. Missing data is an error, not a zero.
    const count=async(table:string,filter?:[string,string],unresolved=false)=>{
      let q=admin.from(table).select("id",{head:true,count:"exact"});
      if(filter)q=q.eq(filter[0],filter[1]);
      if(unresolved)q=q.is("resolved_at",null);
      const r=await q;
      if(r.error||r.count===null)throw new StudioError(503,"Unable to load platform counts.");
      return r.count;
    };
    if(action==="overview"){
      const [accounts,approved,pending,suspended,declined,teams,copies,invites,errors,policy,recent]=await Promise.all([
        count("profiles"),count("profiles",["status","approved"]),count("profiles",["status","pending"]),
        count("profiles",["status","suspended"]),count("profiles",["status","declined"]),
        count("teams"),count("cuemap_operational_events",["event_type","copy_link"]),
        count("cuemap_operational_events",["event_type","copy_invite"]),
        count("cuemap_operational_events",["event_type","client_error"],true),
        admin.from("platform_settings").select("auto_approve").single(),
        admin.from("cuemap_studio_audit").select("action,target,created_at").order("created_at",{ascending:false}).limit(10),
      ]);
      if(policy.error||recent.error)throw new StudioError(503,"Platform overview unavailable.");
      return reply(200,{settings,accounts,approved,pending,suspended,declined,teams,copies,invites,errors,auto_approve:policy.data.auto_approve===true,audit:recent.data||[]});
    }
    if(action==="accounts"){
      const start=offsetOf(b.offset);
      const r=await admin.from("profiles").select("id,username,display_name,status,is_owner",{count:"exact"}).order("username").range(start,start+49);
      if(r.error)throw new StudioError(503,"Account list unavailable.");
      return reply(200,{rows:r.data||[],total:r.count,offset:start});
    }
    if(action==="teams"){
      const r=await admin.rpc("cuemap_studio_team_summary",{p_offset:offsetOf(b.offset)});
      if(r.error)throw new StudioError(503,"Team list unavailable.");
      return reply(200,{rows:r.data||[],total:await count("teams"),offset:offsetOf(b.offset)});
    }
    if(action==="review_account"){
      if(typeof b.target!=="string"||!uuid.test(b.target)||!["pending","approved","declined","suspended"].includes(b.decision)||b.target===owner)return reply(400,{error:"Invalid account status request."});
      const t=await admin.from("profiles").select("is_owner").eq("id",b.target).maybeSingle();
      if(t.error||!t.data||t.data.is_owner!==false)return reply(403,{error:"Owner account status is protected."});
      // Existing user-scoped RPC retains all original database checks.
      const r=await scoped.rpc("review_account",{target:b.target,decision:b.decision});
      if(r.error)throw new StudioError(409,"Account review rejected by the backend.");
      await audit("account_reviewed",b.target+" "+b.decision);
      return reply(200,{ok:true});
    }
    if(action==="auto_approval"){
      if(typeof b.enabled!=="boolean")return reply(400,{error:"Invalid approval setting."});
      const r=await scoped.rpc("set_auto_approval",{enabled:b.enabled});
      if(r.error)throw new StudioError(409,"Could not change approval setting.");
      await audit("auto_approval_changed",String(b.enabled));
      return reply(200,{ok:true});
    }
    if(action==="errors"||action==="audit"){
      const start=offsetOf(b.offset);
      const q=action==="audit"
        ?admin.from("cuemap_studio_audit").select("id,action,target,created_at",{count:"exact"})
        :admin.from("cuemap_operational_events").select("id,platform,app_version,error_code,created_at,resolved_at",{count:"exact"}).eq("event_type","client_error");
      const r=await q.order("created_at",{ascending:false}).range(start,start+49);
      if(r.error)throw new StudioError(503,"Activity history unavailable.");
      return reply(200,{rows:r.data||[],total:r.count,offset:start});
    }
    if(action==="resolve_error"){
      if(!Number.isSafeInteger(b.id)||b.id<1)return reply(400,{error:"Invalid incident."});
      const r=await admin.from("cuemap_operational_events").update({resolved_at:new Date().toISOString()})
        .eq("id",b.id).eq("event_type","client_error").is("resolved_at",null).select("id");
      if(r.error||!r.data?.length)throw new StudioError(409,"Incident unavailable or resolved.");
      await audit("incident_resolved",String(b.id));
      return reply(200,{ok:true});
    }
    if(action==="deployments"){
      if(!token)return reply(200,{settings,runs:[],jobs:[],artifacts:[],notices:["Set CUEMAP_GITHUB_TOKEN in Supabase Edge Function secrets."]});
      const notices:string[]=[];
      const safeRuns=async(w:string,branch:string)=>{
        try{return await recentRuns(token,w,branch);}catch(e){notices.push(w+": "+(e instanceof StudioError?e.message:"Unavailable."));return [];}
      };
      const [tests,published]=await Promise.all([safeRuns("build-apps.yml","development"),safeRuns("deploy.yml","main")]);
      const jobs:any[]=[],artifacts:any[]=[];
      for(const run of [tests[0],published[0]].filter(Boolean)){
        try{
          const j=await github(token,"/actions/runs/"+run.id+"/jobs?per_page=50");
          jobs.push(...(Array.isArray(j.jobs)?j.jobs:[]).map(ghJob));
          const a=await github(token,"/actions/runs/"+run.id+"/artifacts?per_page=50");
          artifacts.push(...(Array.isArray(a.artifacts)?a.artifacts:[]).map((x:any)=>({
            id:Number(x.id),name:short(x.name),expired:!!x.expired,size:Number(x.size_in_bytes),
            url:web+"/actions/runs/"+run.id,
          })));
        }catch(e){notices.push("Run "+run.id+": "+(e instanceof StudioError?e.message:"Unavailable."));}
      }
      return reply(200,{settings,runs:[...tests,...published],jobs,artifacts,notices});
    }
    if(action==="build"||action==="publish_web"){
      if(!writes)return reply(403,{error:"Deployment writes are disabled. Enable them on the backend when ready."});
      if(action==="build"&&!allowedPlatforms.has(b.platform))return reply(400,{error:"Invalid platform."});
      // Only the two known workflow files and branches are accepted. Explicit
      // UI confirmation is required; no arbitrary URLs, refs, commands or inputs.
      if(b.confirm!==true)return reply(400,{error:"Confirm the deployment request."});
      const wf=action==="build"?"build-apps.yml":"deploy.yml";
      const branch=action==="build"?"development":"main";
      await github(token,"/actions/workflows/"+wf+"/dispatches",{
        ref:branch,...(action==="build"?{inputs:{platform:b.platform}}:{})
      });
      await audit(action==="build"?"test_build_requested":"web_publish_requested",action==="build"?b.platform:"main");
      return reply(200,{ok:true,message:"Request accepted by GitHub. Refresh Deployments to see the run."});
    }
    return reply(400,{error:"Unknown Owner Studio action."});
  }catch(e){
    if(e instanceof StudioError)return reply(e.status,{error:e.message});
    return reply(500,{error:"Owner Studio request failed. Please retry."});
  }
});
