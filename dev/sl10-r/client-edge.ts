// DEV deployment candidate; no production or secret provisioning.
import {createClient} from 'npm:@supabase/supabase-js@2.119.2';
import {createAriaClient} from './aria-client.mjs';
const env=(k:string)=>Deno.env.get(k)||'';
const project=env('SUPABASE_URL');
const hex=(s:string)=>{if(!/^(?:[0-9a-f]{2})+$/.test(s))throw Error('key_unavailable');return Uint8Array.from(s.match(/../g)!,p=>parseInt(p,16));};
Deno.serve(async req=>{
 if(project!=='https://iybnjrnysiikbtokyshg.supabase.co')return new Response(null,{status:403});
 const sb=createClient(project,env('SUPABASE_SERVICE_ROLE_KEY'),{auth:{persistSession:false,autoRefreshToken:false},db:{retry:false}});
 const cfg=await sb.rpc('sl10r_dev_client_origin');
 const origin=cfg.data;
 if(cfg.error||typeof origin!=='string'||!/^https:\/\/[a-z0-9-]+-simplelife-inbox-p2-preview\.robvg9\.workers\.dev$/.test(origin)||req.headers.get('origin')!==origin)return new Response(null,{status:403});
 const cors={'access-control-allow-origin':origin,'access-control-allow-methods':'POST,OPTIONS','access-control-allow-headers':'authorization,apikey,x-client-info,content-type','vary':'Origin','cache-control':'no-store'};
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 try{
  const handler=createAriaClient({enabled:true,projectUrl:project,origin,
   authenticate:async (r:Request)=>{const token=r.headers.get('authorization')||'';if(!/^Bearer \S+$/.test(token))return null;const {data,error}=await sb.auth.getUser(token.slice(7));return error?null:data.user;},
   prepare:async (id:string,scope:string)=>{const {data,error}=await sb.rpc('sl10r_prepare_aria_request',{p_auth_user_id:id,p_scope:scope});return error?null:data;},
   revokedBinding:async (id:string)=>{const {data,error}=await sb.rpc('sl10r_revoked_binding_v1',{p_auth_user_id:id});return error?null:data;},
   privateKey:await crypto.subtle.importKey('pkcs8',hex(env('SL10R_DEV_PRIVATE_KEY_PKCS8_HEX')),'Ed25519',false,['sign'])
  });
  const response=await handler(req);const headers=new Headers(response.headers);for(const [k,v] of Object.entries(cors))headers.set(k,v);
  return new Response(response.body,{status:response.status,headers});
 }catch{return new Response(JSON.stringify({error:'integration_unavailable'}),{status:503,headers:{...cors,'content-type':'application/json'}});}
});
