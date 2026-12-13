// Wire validation synchronized with ARIA simplelife-consumer-v1. No model runtime.
const HEX=/^[a-f0-9]{64}$/;
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;
const ISO=/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/;
const FIELDS=['v','issuer','audience','grantId','subject','requestId','issuedAt','expiresAt','message','context'];
const SCOPES=new Set(['tasks','goals','areas','projects','habits','agenda']);
const enc=new TextEncoder();
const exact=(o,keys)=>o&&typeof o==='object'&&!Array.isArray(o)&&Object.keys(o).length===keys.length&&keys.every(k=>Object.hasOwn(o,k));
const iso=x=>typeof x==='string'&&ISO.test(x)&&Number.isFinite(Date.parse(x))&&new Date(Date.parse(x)).toISOString()===x;
const uuid=x=>typeof x==='string'&&UUID.test(x);
const hex=x=>typeof x==='string'&&HEX.test(x);
const error=()=>{throw new Error('simplelife_request_rejected')};
const bytes=x=>enc.encode(JSON.stringify(x));
const unhex=x=>Uint8Array.from(x.match(/../g),v=>parseInt(v,16));
export function canonicalSimpleLifeRequest(p,now){
 if(!exact(p,FIELDS)||p.v!==1||p.issuer!=='simplelife-dev'||p.audience!=='aria-dev'||!uuid(p.grantId)||!hex(p.subject)||!uuid(p.requestId)||!iso(p.issuedAt)||!iso(p.expiresAt)||!iso(now))return error();
 const start=Date.parse(p.issuedAt),end=Date.parse(p.expiresAt),t=Date.parse(now);
 if(end<=start||end-start>60000||t<start||t>=end)return error();
 if(typeof p.message!=='string'||!p.message.trim()||p.message.length>2000)return error();
 let context=null;
 if(p.context!==null){
  if(!exact(p.context,['scope','count','truncated'])||!SCOPES.has(p.context.scope)||!Number.isInteger(p.context.count)||p.context.count<0||p.context.count>100||typeof p.context.truncated!=='boolean'||(p.context.truncated&&p.context.count!==100))return error();
  context=[p.context.scope,p.context.count,p.context.truncated];
 }
 return [p.v,p.issuer,p.audience,p.grantId,p.subject,p.requestId,p.issuedAt,p.expiresAt,p.message,context];
}

const SL_DEV='https://iybnjrnysiikbtokyshg.supabase.co';
const ARIA_ENDPOINT='https://kooelfiycieuarlgjonz.supabase.co/functions/v1/aria-app-api-v3/integrations/simplelife/conversation';
const allowedScopes=new Set(['none','tasks','goals','areas','projects','habits','agenda']);
const reply=(data,status)=>new Response(JSON.stringify(data),{status,headers:{'content-type':'application/json','cache-control':'no-store'}});
const toHex=a=>Array.from(new Uint8Array(a),b=>b.toString(16).padStart(2,'0')).join('');
export function createAriaClient({enabled=false,projectUrl,origin,authenticate,prepare,revokedBinding,privateKey,fetchImpl=fetch,clock=()=>new Date().toISOString(),requestId=()=>crypto.randomUUID()}){
 return async req=>{
  if(!enabled||projectUrl!==SL_DEV||req.method!=='POST'||!origin||req.headers.get('origin')!==origin)return reply({error:'integration_unavailable'},403);
  try{
   const u=await authenticate(req);
   if(!uuid(u?.id))return error();
   const raw=await req.text();if(raw.length>12000)return error();
   const b=JSON.parse(raw);
   if(exact(b,['action'])&&b.action==='sync_revocation'){
    const grant=await revokedBinding(u.id);
    if(!grant||!uuid(grant.grantId)||!hex(grant.subject))return error();
    const issuedAt=clock(),id=requestId();
    const p={v:1,issuer:'simplelife-dev',audience:'aria-dev',action:'revoke',grantId:grant.grantId,subject:grant.subject,requestId:id,
     issuedAt,expiresAt:new Date(Date.parse(issuedAt)+60000).toISOString()};
    const signature=toHex(await crypto.subtle.sign('Ed25519',privateKey,bytes(canonicalRevocation(p,issuedAt))));
    const res=await fetchImpl(ARIA_ENDPOINT.replace('/conversation','/revoke'),{method:'POST',headers:{'content-type':'application/json'},
     body:JSON.stringify({request:p,signature}),redirect:'error',credentials:'omit',cache:'no-store',signal:AbortSignal.timeout(8000)});
    if(!res.ok)return error();
    const ack=await res.json();
    if(ack?.revoked!==true||ack.requestId!==id)return error();
    return reply({revoked:true},200);
   }
   if(!exact(b,['message','scope','consent'])||b.consent!==true||typeof b.message!=='string'||!b.message.trim()||b.message.length>2000||!allowedScopes.has(b.scope))return reply({error:'invalid_or_unapproved_request'},400);
   if(privateKey?.type!=='private'||privateKey?.algorithm?.name!=='Ed25519'||!privateKey.usages.includes('sign'))return error();
   // Only server-owned DB data supplies grant identity and context.
   const grant=await prepare(u.id,b.scope);
   if(!grant||!uuid(grant.grantId)||!hex(grant.subject)||((b.scope==='none')!==(grant.context===null))||(grant.context!==null&&grant.context?.scope!==b.scope))return error();
   const now=clock(),id=requestId();
   const p={v:1,issuer:'simplelife-dev',audience:'aria-dev',grantId:grant.grantId,subject:grant.subject,requestId:id,issuedAt:now,expiresAt:new Date(Date.parse(now)+60000).toISOString(),message:b.message.trim(),context:grant.context};
   const signature=toHex(await crypto.subtle.sign('Ed25519',privateKey,bytes(canonicalSimpleLifeRequest(p,now))));
   const response=await fetchImpl(ARIA_ENDPOINT,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({request:p,signature}),redirect:'error',credentials:'omit',cache:'no-store',signal:AbortSignal.timeout(35000)});
   if(!response.ok)return reply({error:'aria_unavailable'},503);
   const result=await response.json();
   if(result?.ok!==true||result.requestId!==id||result.source!=='aria'||result.mode!=='conversation_only'||result.provider!=='openrouter'||typeof result.model!=='string'||result.model!=='meta/muse-ember-1.1:free'||typeof result.text!=='string'||!result.text.trim()||result.text.length>8000)return reply({error:'invalid_aria_response'},502);
   // Re-check local consent after inference, including revocation during a request.
   const current=await prepare(u.id,b.scope);
   if(current?.grantId!==grant.grantId||current.subject!==grant.subject)return error();
   return reply({ok:true,text:result.text,requestId:id,provider:result.provider,model:result.model,mode:result.mode},200);
  }catch{return reply({error:'integration_request_rejected'},403)}
 };
}

const revokeFields=['v','issuer','audience','action','grantId','subject','requestId','issuedAt','expiresAt'];
export function canonicalRevocation(p,now){
 if(!exact(p,revokeFields)||p.v!==1||p.action!=='revoke'||p.issuer!=='simplelife-dev'||p.audience!=='aria-dev'||
    !uuid(p.grantId)||!uuid(p.requestId)||!hex(p.subject)||!iso(now)||!iso(p.issuedAt)||!iso(p.expiresAt))return error();
 const start=Date.parse(p.issuedAt),end=Date.parse(p.expiresAt),time=Date.parse(now);
 if(time<start||time>=end||end-start>60000)return error();
 return revokeFields.map(k=>p[k]);
}
