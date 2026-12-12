import test from 'node:test';
import assert from 'node:assert/strict';
import {createSourceHandler,createDestinationHandler} from '../dev/sl11/receipt-handlers.mjs';
const userId='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',linkId='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',contactId='cccccccc-cccc-4ccc-8ccc-cccccccccccc',receiptId='dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const destOrigin='https://simplelife-dev.example.invalid',sourceOrigin='https://cuevacoin-dev.example.invalid';
const now='2026-12-11T22:01:00.000Z';
const challenge={v:1,audience:'simplelife-dev',nonce:'a'.repeat(64),binding:'b'.repeat(64),source:'cuevacoin',metric:'payable_contact_total',scope:{contactId},unit:'CUP',period:{from:'2026-12-11',to:'2026-12-11'},issuedAt:'2026-12-11T22:00:00.000Z',expiresAt:'2026-12-11T22:05:00.000Z'};
const post=(origin,body)=>new Request(origin,{method:'POST',headers:{origin,'content-type':'application/json'},body:JSON.stringify(body)});
async function setup(){
 const dest=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']),source=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']);
 let redeemed=false,reads=0;
 const serviceRpc=async(name,args)=>{
  assert.equal(args.p_auth_user_id,userId);assert.equal(args.p_link_id,linkId);
  if(name==='sl11_issue_metric_challenge')return {data:challenge};
  if(redeemed)return {error:'replay'};
  redeemed=true;assert.equal(args.p_receipt.valueMinor,'0');return {data:receiptId};
 };
 const d=createDestinationHandler({origin:destOrigin,enabled:true,authenticate:async()=>({id:userId}),serviceRpc,destinationPrivateKey:dest.privateKey,destinationPublicKey:dest.publicKey,sourceKeys:{cuevacoin:{keyId:'cc-v1',publicKey:source.publicKey}},clock:()=>now});
 const options={source:'cuevacoin',origin:sourceOrigin,enabled:true,authenticate:async()=>({id:userId,rpc:async(name,args)=>{reads++;assert.equal(name,'list_obligations');assert.equal(args.p_contact_id,contactId);assert.equal(args.p_direction,'payable');return {data:[]}}}),authorize:async()=>true,keys:{destinationPublicKey:dest.publicKey,sourcePrivateKey:source.privateKey,sourceKeyId:'cc-v1'},clock:()=>now};
 const s=createSourceHandler(options);
 return {d,s,options,reads:()=>reads};
}
test('signed source-to-destination flow uses source session and one-use server persistence',async()=>{
 const {d,s,reads}=await setup();
 const issued=await d(post(destOrigin,{action:'issue',linkId,from:'2026-12-11',to:'2026-12-11'}));assert.equal(issued.status,200);
 const challengeEnvelope=await issued.json();
 const granted=await s(post(sourceOrigin,{envelope:challengeEnvelope,approve:true}));assert.equal(granted.status,200);
 const receiptEnvelope=await granted.json();assert.equal(reads(),1);
 const payload={action:'redeem',linkId,challengeEnvelope,receiptEnvelope};
 const result=await d(post(destOrigin,payload));assert.equal(result.status,200);assert.deepEqual(await result.json(),{receiptId});
 assert.equal((await d(post(destOrigin,payload))).status,403);
});
test('source refuses wrong origin, missing consent, disabled feature and denied scope before data read',async()=>{
 const {d,s,options,reads}=await setup();const envelope=await (await d(post(destOrigin,{action:'issue',linkId,from:'2026-12-11',to:'2026-12-11'}))).json();
 assert.equal((await s(post(destOrigin,{envelope,approve:true}))).status,403);
 assert.equal((await s(post(sourceOrigin,{envelope,approve:false}))).status,400);
 assert.equal((await createSourceHandler({...options,enabled:false})(post(sourceOrigin,{envelope,approve:true}))).status,403);
 assert.equal((await createSourceHandler({...options,authorize:async()=>false})(post(sourceOrigin,{envelope,approve:true}))).status,403);
 assert.equal(reads(),0);
});

test('BattleCruiser refuses inventory without independently complete snapshot',async()=>{
 const dest=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']),source=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']);
 const c={...challenge,source:'battlecruiser',metric:'inventory_value',scope:{warehouseId:contactId}};
 const {signChallenge}=await import('../dev/sl11/receipt-protocol.mjs');
 const envelope=await signChallenge(c,dest.privateKey);
 let reads=0;
 const opts={source:'battlecruiser',origin:sourceOrigin,enabled:true,authenticate:async()=>({id:userId,rpc:async()=>{reads++;throw Error('unexpected separate read')}}),authorize:async()=>true,keys:{destinationPublicKey:dest.publicKey,sourcePrivateKey:source.privateKey,sourceKeyId:'bc-v1'},clock:()=>now};
 assert.equal((await createSourceHandler(opts)(post(sourceOrigin,{envelope,approve:true}))).status,403);
 const ordinary=[{producto_id:receiptId,cantidad:2,costo_promedio:4,valor_inventario:8}];
 assert.equal((await createSourceHandler({...opts,inventorySnapshot:async()=>({ordinary,mixed:[],complete:false})})(post(sourceOrigin,{envelope,approve:true}))).status,403);
 const r=await createSourceHandler({...opts,inventorySnapshot:async()=>({ordinary,mixed:[],complete:true})})(post(sourceOrigin,{envelope,approve:true}));
 assert.equal(r.status,200);assert.equal((await r.json()).receipt.valueMinor,'800');assert.equal(reads,0);
});

test('source inspection verifies the signed challenge without reading financial rows',async()=>{
 const {d,s,reads}=await setup();
 const envelope=await (await d(post(destOrigin,{action:'issue',linkId,from:'2026-12-11',to:'2026-12-11'}))).json();
 const inspected=await s(post(sourceOrigin,{action:'inspect',envelope}));assert.equal(inspected.status,200);
 const value=await inspected.json();assert.equal(value.verified,true);assert.deepEqual(value.scope,{contactId});assert.equal(reads(),0);
 const changed={...envelope,challenge:{...envelope.challenge,unit:'USD'}};
 assert.equal((await s(post(sourceOrigin,{action:'inspect',envelope:changed}))).status,403);assert.equal(reads(),0);
 const issued=await s(post(sourceOrigin,{envelope,approve:true}));assert.equal(issued.status,200);assert.equal(reads(),1);
});
