import test from 'node:test';
import assert from 'node:assert/strict';
import {canonicalRevocation,createAriaClient,canonicalSimpleLifeRequest} from '../dev/sl10-r/aria-client.mjs';
const uid='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',gid='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',rid='cccccccc-cccc-4ccc-8ccc-cccccccccccc',now='2026-12-11T23:00:00.000Z',origin='https://simplelife-dev.example.invalid';
const post=(body,where=origin)=>new Request(origin,{method:'POST',headers:{origin:where,'content-type':'application/json'},body:JSON.stringify(body)});
async function setup(){
 const kp=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']);let calls=0;
 const opts={enabled:true,projectUrl:'https://iybnjrnysiikbtokyshg.supabase.co',origin,privateKey:kp.privateKey,authenticate:async()=>({id:uid}),prepare:async(id,scope)=>{assert.equal(id,uid);assert.equal(scope,'tasks');return {grantId:gid,subject:'a'.repeat(64),context:{scope,count:7,truncated:false}}},clock:()=>now,requestId:()=>rid,fetchImpl:async(url,req)=>{
  calls++;assert.equal(url,'https://kooelfiycieuarlgjonz.supabase.co/functions/v1/aria-app-api-v3/integrations/simplelife/conversation');assert.equal(req.credentials,'omit');assert.equal(req.redirect,'error');assert.equal(Object.hasOwn(req.headers,'authorization'),false);
  const {request,signature}=JSON.parse(req.body);assert.equal(request.context.count,7);assert.equal(request.requestId,rid);
  const sig=Uint8Array.from(signature.match(/../g),p=>parseInt(p,16));
  assert.equal(await crypto.subtle.verify('Ed25519',kp.publicKey,sig,new TextEncoder().encode(JSON.stringify(canonicalSimpleLifeRequest(request,now)))),true);
  return Response.json({ok:true,requestId:rid,source:'aria',mode:'conversation_only',provider:'openrouter',model:'meta/muse-ember-1.1:free',text:'Respuesta de ARIA'});
 }};
 return {opts,calls:()=>calls};
}
test('signs server-derived context and calls only canonical ARIA endpoint',async()=>{const {opts,calls}=await setup();const r=await createAriaClient(opts)(post({message:'Ayúdame',scope:'tasks',consent:true}));assert.equal(r.status,200);assert.equal((await r.json()).text,'Respuesta de ARIA');assert.equal(calls(),1)});
test('denies unauthenticated, disabled, wrong origin, no consent or client-supplied context',async()=>{const {opts,calls}=await setup(),b={message:'Ayúdame',scope:'tasks',consent:true};for(const r of [await createAriaClient({...opts,enabled:false})(post(b)),await createAriaClient({...opts,authenticate:async()=>null})(post(b)),await createAriaClient(opts)(post(b,'https://other.invalid')),await createAriaClient(opts)(post({...b,consent:false})),await createAriaClient(opts)(post({...b,context:{count:999}})),await createAriaClient({...opts,prepare:async()=>null})(post(b))])assert.ok(r.status>=400);assert.equal(calls(),0)});

test('agenda is opt-in and a revoked binding suppresses an in-flight answer',async()=>{
 for(const revoked of [false,true]){
  const {opts}=await setup();let reads=0;
  const h=createAriaClient({...opts,prepare:async(id,scope)=>{
   assert.equal(scope,'agenda');reads++;
   if(revoked&&reads>1)return null;
   return {grantId:gid,subject:'a'.repeat(64),context:{scope,count:7,truncated:false}};
  }});
  const res=await h(post({message:'Agenda',scope:'agenda',consent:true}));
  assert.equal(res.status,revoked?403:200);assert.equal(reads,2);
 }
});

test('remote revocation signs only disabled server-owned grants and checks the acknowledgement',async()=>{
 const {opts}=await setup(),body={action:'sync_revocation'};
 let calls=0;
 const key=await crypto.subtle.generateKey('Ed25519',true,['sign','verify']);
 let mismatch=false;
 const config={...opts,privateKey:key.privateKey,revokedBinding:async actor=>actor===uid?{grantId:gid,subject:'a'.repeat(64)}:null,
  fetchImpl:async(url,request)=>{
   calls++;
   assert.ok(url.endsWith('/integrations/simplelife/revoke'));
   assert.equal(request.credentials,'omit');assert.equal(request.redirect,'error');
   assert.deepEqual(Object.keys(request.headers),['content-type']);
   const {request:p,signature}=JSON.parse(request.body);
   assert.equal(p.grantId,gid);assert.equal(p.action,'revoke');
   const payload=canonicalRevocation(p,now);
   assert.deepEqual(payload,[1,'simplelife-dev','aria-dev','revoke',gid,'a'.repeat(64),rid,now,'2026-12-11T23:01:00.000Z']);
   assert.ok(await crypto.subtle.verify('Ed25519',key.publicKey,Buffer.from(signature,'hex'),new TextEncoder().encode(JSON.stringify(payload))));
   return Response.json({revoked:true,requestId:mismatch?uid:rid});
  }};
 const h=createAriaClient(config);
 assert.ok((await h(post({...body,grantId:gid}))).status>=400);
 assert.equal((await createAriaClient({...config,revokedBinding:async()=>null})(post(body))).status,403);
 assert.equal(calls,0);
 assert.deepEqual(await (await h(post(body))).json(),{revoked:true});
 mismatch=true;
 assert.equal((await h(post(body))).status,403);
 assert.equal(calls,2);
});
