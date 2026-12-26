import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import test from 'node:test';
import { webcrypto } from 'node:crypto';

const source = readFileSync(new URL('../../supabase/functions/owner-studio/index.ts', import.meta.url), 'utf8');
const js = stripTypeScriptTypes(source.replace(/^import .*?;\s*$/m, ''), {mode:'strip'});
const owner = '98765432-1234-1234-1234-123456789abc';

function harness(options = {}) {
  let handle, config = {lock_enabled: options.lock !== false, lock_minutes: 10};
  let session = null;
  const calls=[];
  const result = (data) => ({data,error:null});
  const table = (name) => {
    let operation='select', payload, filters={};
    const query = {
      select(){return query;},
      eq(k,v){filters[k]=v;return query;},
      gt(k,v){filters[k]=v;return query;},
      update(v){operation='update';payload=v;return query;},
      upsert(v){operation='upsert';payload=v;return query;},
      insert(v){operation='insert';payload=v;return query;},
      delete(){operation='delete';return query;},
      async maybeSingle(){
        if(name==='profiles')return result({id:owner,is_owner:options.owner!==false,status:options.suspended?'suspended':'approved'});
        if(name==='cuemap_owner_config')return result(config);
        if(name==='cuemap_owner_unlock')return result(session&&session.token_hash===filters.token_hash&&session.expires_at>filters.expires_at?session:null);
        throw Error('unexpected table: '+name);
      },
      then(resolve,reject){
        try {
          if(name==='cuemap_owner_unlock'&&operation==='upsert')session=payload;
          if(name==='cuemap_owner_unlock'&&operation==='delete'&&(!filters.token_hash||session?.token_hash===filters.token_hash))session=null;
          if(name==='cuemap_owner_config'&&operation==='update')config={...config,...payload};
          if(name==='cuemap_studio_audit')calls.push(['audit',payload.action]);
          return Promise.resolve(result(null)).then(resolve,reject);
        }catch(e){return Promise.reject(e).then(resolve,reject);}
      },
    };
    return query;
  };
  const admin = {from:table,rpc:async()=>result(options.limit!==true)};
  const scoped = {auth:{getUser:async()=>({data:{user:options.invalid?null:{id:owner,email:'owner@example.invalid'}},error:options.invalid?{}:null})}};
  const verify = {auth:{
    signInWithPassword:async({password})=>({data:{user:password==='correct'?{id:owner}:null},error:password==='correct'?null:{}}),
    signOut:async()=>result(null),
  }};
  vm.runInNewContext(js,{
    Request,Response,Headers,AbortSignal,TextEncoder,crypto:webcrypto,console,
    Deno:{serve:fn=>{handle=fn;},env:{get:name=>({SUPABASE_URL:'https://example.invalid',SUPABASE_ANON_KEY:'anon',SUPABASE_SERVICE_ROLE_KEY:'service',CUEMAP_GITHUB_TOKEN:options.token?'test-secret':undefined,CUEMAP_ENABLE_DEPLOYMENTS:options.writes?'true':undefined})[name]}},
    createClient:(_,key,opts)=>key==='service'?admin:opts.global?scoped:verify,
    fetch:async(url,opts)=>{calls.push(['github',url,JSON.parse(opts.body)]);return new Response(null,{status:204});},
  });
  return {calls,invoke:async(body,auth=true)=>{
    const res=await handle(new Request('https://example.invalid',{method:'POST',headers:{'Content-Type':'application/json',...(auth?{Authorization:'Bearer session'}:{})},body:JSON.stringify(body)}));
    return {status:res.status,body:await res.json()};
  }};
}
test('rejects anonymous, expired and non-owner callers even if the gate is disabled',async()=>{
  assert.equal((await harness().invoke({action:'status'},false)).status,401);
  assert.equal((await harness({invalid:true}).invoke({action:'status'})).status,401);
  assert.equal((await harness({owner:false,lock:false}).invoke({action:'status'})).status,403);
  assert.equal((await harness({suspended:true}).invoke({action:'status'})).status,403);
});
test('locked studio rejects privileged requests and does not disclose secrets',async()=>{
  const h=harness({token:true,writes:true});
  const r=await h.invoke({action:'status'});
  assert.equal(r.body.settings.lock_enabled,true);
  assert.equal(JSON.stringify(r.body).includes('test-secret'),false);
  assert.equal((await h.invoke({action:'overview'})).status,423);
  assert.equal((await h.invoke({action:'build',platform:'linux',confirm:true})).status,423);
  assert.equal(h.calls.length,0);
});
test('reauthentication, lock, and revoked tokens',async()=>{
  const h=harness({token:true,writes:true});
  assert.equal((await h.invoke({action:'unlock',password:'wrong'})).status,403);
  const unlock=await h.invoke({action:'unlock',password:'correct'});
  assert.equal(unlock.status,200);
  const token=unlock.body.unlock_token;
  assert.match(token,/^[a-f0-9]{64}$/);
  assert.equal((await h.invoke({action:'lock',unlock_token:token})).status,200);
  assert.equal((await h.invoke({action:'overview',unlock_token:token})).status,423);
  assert.equal((await harness({limit:true}).invoke({action:'unlock',password:'correct'})).status,429);
});
test('dispatch requires backend flag, explicit confirmation and allowed platform',async()=>{
  const h=harness({lock:false,token:true,writes:true});
  assert.equal((await h.invoke({action:'build',platform:'linux'})).status,400);
  assert.equal((await h.invoke({action:'build',platform:'ios',confirm:true})).status,400);
  assert.equal((await harness({lock:false,token:true}).invoke({action:'build',platform:'linux',confirm:true})).status,403);
  assert.equal((await h.invoke({action:'build',platform:'linux',confirm:true,ref:'evil'})).status,200);
  assert.deepEqual(h.calls.find(c=>c[0]==='github').slice(1),['https://api.github.com/repos/BlessingMusona/cuemap/actions/workflows/build-apps.yml/dispatches',{ref:'development',inputs:{platform:'linux'}}]);
  assert.equal((await h.invoke({action:'publish_web',confirm:true})).status,200);
  assert.deepEqual(h.calls.filter(c=>c[0]==='github')[1].slice(1),['https://api.github.com/repos/BlessingMusona/cuemap/actions/workflows/deploy.yml/dispatches',{ref:'main'}]);
});
test('enabling the lock invalidates an unlocked management session',async()=>{
  const h=harness({lock:false});
  assert.equal((await h.invoke({action:'set_lock',enabled:true,minutes:5})).status,200);
  assert.equal((await h.invoke({action:'status'})).body.settings.lock_enabled,true);
  assert.equal((await h.invoke({action:'accounts'})).status,423);
});
