// DEV deployment adapter for the destination. No key material is committed.
// This file is bundled with receipt-handlers, receipt-protocol and domain projection.
import {createClient} from 'npm:@supabase/supabase-js@2.119.2';
import {createDestinationHandler} from './receipt-handlers.mjs';
const DEV='https://iybnjrnysiikbtokyshg.supabase.co';
const env=(name:string)=>Deno.env.get(name)||'';
const hex=(s:string)=>{if(!/^(?:[0-9a-f]{2})+$/.test(s))throw Error('key_unavailable');return Uint8Array.from(s.match(/../g)!,v=>parseInt(v,16))};
const privateKey=async(s:string)=>crypto.subtle.importKey('pkcs8',hex(s),'Ed25519',false,['sign']);
const publicKey=async(s:string)=>crypto.subtle.importKey('raw',hex(s),'Ed25519',false,['verify']);
const origin=env('SL11_PREVIEW_ORIGIN');
const project=env('SUPABASE_URL');
const allowed=()=>project===DEV&&env('SL11_DEV_ENABLED')==='true'&&/^https:\/\/[a-z0-9-]+-simplelife-inbox-p2-preview\.robvg9\.workers\.dev$/.test(origin);
const cors={'access-control-allow-origin':origin,'access-control-allow-methods':'POST,OPTIONS','access-control-allow-headers':'authorization,apikey,x-client-info,content-type','vary':'Origin','cache-control':'no-store'};
Deno.serve(async req=>{
 if(!allowed()||req.headers.get('origin')!==origin)return new Response(null,{status:403});
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 try{
  const service=createClient(project,env('SUPABASE_SERVICE_ROLE_KEY'),{auth:{persistSession:false,autoRefreshToken:false}});
  const keys=JSON.parse(env('SL11_SOURCE_PUBLIC_KEYS'));
  const sourceKeys:Record<string,{keyId:string,publicKey:CryptoKey}>={};
  for(const name of ['battlecruiser','cuevacoin'])if(keys[name])sourceKeys[name]={keyId:keys[name].keyId,publicKey:await publicKey(keys[name].publicKeyHex)};
  const handler=createDestinationHandler({origin,enabled:true,
   authenticate:async (r:Request)=>{const auth=r.headers.get('authorization')||'';if(!/^Bearer \S+$/.test(auth))return null;const {data,error}=await service.auth.getUser(auth.slice(7));return error?null:data.user;},
   serviceRpc:(name:string,args:Record<string,unknown>)=>service.rpc(name,args),
   destinationPrivateKey:await privateKey(env('SL11_DEST_PRIVATE_KEY_PKCS8_HEX')),
   destinationPublicKey:await publicKey(env('SL11_DEST_PUBLIC_KEY_HEX')),sourceKeys
  });
  const result=await handler(req);const headers=new Headers(result.headers);for(const [k,v] of Object.entries(cors))headers.set(k,v);
  return new Response(result.body,{status:result.status,headers});
 }catch{return new Response(JSON.stringify({error:'integration_unavailable'}),{status:503,headers:{...cors,'content-type':'application/json'}})}
});
