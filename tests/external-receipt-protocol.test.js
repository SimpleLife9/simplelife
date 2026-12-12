import test from 'node:test';
import assert from 'node:assert/strict';
import {signChallenge,issueReceipt,verifyReceipt} from '../dev/sl11/receipt-protocol.mjs';
const contactId='bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb';
const now='2026-12-11T22:01:00.000Z';
const challenge={v:1,audience:'simplelife-dev',nonce:'a'.repeat(64),binding:'b'.repeat(64),source:'cuevacoin',metric:'payable_contact_total',scope:{contactId},unit:'CUP',period:{from:'2026-12-11',to:'2026-12-11'},issuedAt:'2026-12-11T22:00:00.000Z',expiresAt:'2026-12-11T22:05:00.000Z'};
async function setup(){
 const dest=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']);
 const source=await crypto.subtle.generateKey('Ed25519',false,['sign','verify']);
 const opts={destinationPublicKey:dest.publicKey,sourcePrivateKey:source.privateKey,sourceKeyId:'cc-test-v1',expectedSource:'cuevacoin',now,authorizeAndRead:async c=>({source:c.source,metric:c.metric,scope:c.scope,unit:c.unit,period:c.period,observedAt:now,valueMinor:'100000000',minorUnitScale:2,quality:'source_reported'})};
 const envelope=await signChallenge(challenge,dest.privateKey);
 const verify={pendingChallenge:challenge,sourcePublicKey:source.publicKey,expectedKeyId:'cc-test-v1',now};
 return {opts,envelope,verify,dest,source};
}
test('signed challenge and scoped receipt round trip, no raw debt data',async()=>{
 const {opts,envelope,verify}=await setup();
 const receipt=await issueReceipt(envelope,opts),accepted=await verifyReceipt(receipt,verify);
 assert.equal(accepted.receipt.valueMinor,'100000000');assert.match(accepted.receiptSha256,/^[a-f0-9]{64}$/);
 assert.equal(Object.hasOwn(accepted.receipt,'description'),false);
});
test('unsigned/tampered challenge rejected before source read',async()=>{
 const {opts,envelope}=await setup();let reads=0;
 const read={...opts,authorizeAndRead:async()=>{reads++;return null}};
 await assert.rejects(issueReceipt({...envelope,challenge:{...challenge,unit:'USD'}},read));
 await assert.rejects(issueReceipt(envelope,{...read,expectedSource:'battlecruiser'}));
 await assert.rejects(issueReceipt(envelope,{...read,now:challenge.expiresAt}));assert.equal(reads,0);
});
test('source denial or wrong projection cannot issue receipt',async()=>{
 const {opts,envelope}=await setup();
 await assert.rejects(issueReceipt(envelope,{...opts,authorizeAndRead:async()=>null}));
 await assert.rejects(issueReceipt(envelope,{...opts,authorizeAndRead:async c=>({...await opts.authorizeAndRead(c),unit:'USD'})}));
 await assert.rejects(issueReceipt(envelope,{...opts,authorizeAndRead:async c=>({...await opts.authorizeAndRead(c),observedAt:'2026-12-11T21:59:00.000Z'})}));
});
test('tampered amount, missing scope, substituted key, nonce and binding rejected',async()=>{
 const {opts,envelope,verify,dest}=await setup(),r=await issueReceipt(envelope,opts);
 await assert.rejects(verifyReceipt({...r,receipt:{...r.receipt,valueMinor:'0'}},verify));
 await assert.rejects(verifyReceipt({...r,receipt:{...r.receipt,scope:{}}},verify));
 await assert.rejects(verifyReceipt(r,{...verify,sourcePublicKey:dest.publicKey}));
 await assert.rejects(verifyReceipt(r,{...verify,expectedKeyId:'wrong'}));
 await assert.rejects(verifyReceipt(r,{...verify,pendingChallenge:{...challenge,nonce:'c'.repeat(64)}}));
 await assert.rejects(verifyReceipt(r,{...verify,pendingChallenge:{...challenge,binding:'c'.repeat(64)}}));
 await assert.rejects(verifyReceipt(r,{...verify,now:challenge.expiresAt}));
});
test('strict payload rejects extra data and malformed money',async()=>{
 const {opts,envelope,verify,dest}=await setup(),r=await issueReceipt(envelope,opts);
 await assert.rejects(signChallenge({...challenge,ownerName:'private'},dest.privateKey));
 await assert.rejects(verifyReceipt({...r,receipt:{...r.receipt,description:'private'}},verify));
 await assert.rejects(issueReceipt(envelope,{...opts,authorizeAndRead:async c=>({...await opts.authorizeAndRead(c),valueMinor:'1e8'})}));
});
