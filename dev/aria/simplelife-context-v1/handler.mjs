// Explicitly DEV-only, no model, mission or memory authority.
export const ARIA_DEV_URL='https://kooelfiycieuarlgjonz.supabase.co';
export const SIMPLELIFE_DEV_URL='https://iybnjrnysiikbtokyshg.supabase.co';
const sourceKey='sb_publishable_DpOMj8RbSkN6zgZFaxvmdw_orMCAYHu';
const scopes=new Set(['tasks','goals','areas','projects','habits']);
export function allowedOrigin(origin){return origin==='https://phase10-aria-20261210-simplelife-inbox-p2-preview.robvg9.workers.dev'||/^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(origin);}
async function readBody(request){
 if(!request.body)throw Error('body_required');
 const reader=request.body.getReader();let size=0,text='';const decoder=new TextDecoder('utf-8',{fatal:true});
 try{while(true){const {done,value}=await reader.read();if(done)break;size+=value.byteLength;if(size>512){await reader.cancel();throw Error('body_limit');}text+=decoder.decode(value,{stream:true});}text+=decoder.decode();}finally{reader.releaseLock();}
 return JSON.parse(text);
}
export function createHandler({projectUrl,fetchImpl=fetch}){
 return async request=>{
  const origin=request.headers.get('origin');
  const headers={'content-type':'application/json','cache-control':'no-store','vary':'Origin'};
  if(origin&&allowedOrigin(origin))headers['access-control-allow-origin']=origin;
  const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers});
  if(projectUrl!==ARIA_DEV_URL)return json({error:'dev_environment_required'},503);
  if(origin&&!allowedOrigin(origin))return json({error:'origin_denied'},403);
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:{...headers,'access-control-allow-methods':'POST, OPTIONS','access-control-allow-headers':'content-type','access-control-max-age':'60'}});
  if(request.method!=='POST')return json({error:'method_not_allowed'},405);
  if(!request.headers.get('content-type')?.startsWith('application/json'))return json({error:'invalid_content_type'},415);
  let body;try{body=await readBody(request);}catch{return json({error:'invalid_body'},400);}
  if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).length!==1||typeof body.ticket!=='string'||!(/^[0-9a-f]{64}$/).test(body.ticket))return json({error:'invalid_capability'},400);
  try{
   const result=await fetchImpl(SIMPLELIFE_DEV_URL+'/rest/v1/rpc/aria_dev_redeem_context_ticket',{method:'POST',headers:{apikey:sourceKey,'content-type':'application/json'},body:JSON.stringify({p_ticket:body.ticket}),redirect:'error',signal:AbortSignal.timeout(8000),cache:'no-store',credentials:'omit'});
   if(result.status===401||result.status===403)return json({error:'invalid_or_revoked_capability'},403);
   if(!result.ok)return json({error:'source_unavailable'},503);
   const value=await result.json();
   if(!value||!scopes.has(value.scope)||!Number.isInteger(value.count)||value.count<0||value.count>100||typeof value.truncated!=='boolean'||(value.truncated&&value.count!==100))return json({error:'invalid_source_response'},502);
   return json({environment:'ARIA_DEV',mode:'read_only_context',model_inference:'disabled',scope:value.scope,count:value.count,truncated:value.truncated});
  }catch{return json({error:'source_unavailable'},503);}
 };
}
