import test from 'node:test';
import assert from 'node:assert/strict';
import {createHandler,ARIA_DEV_URL,SIMPLELIFE_DEV_URL} from './handler.mjs';
const ticket='a'.repeat(64);
const request=(body,origin='https://phase10-aria-20261210-simplelife-inbox-p2-preview.robvg9.workers.dev')=>new Request(ARIA_DEV_URL,{method:'POST',headers:{origin,'content-type':'application/json'},body:JSON.stringify(body)});
const source=(value,status=200)=>new Response(JSON.stringify(value),{status});
test('ARIA DEV bridge rejects environment, origin, extra fields and malformed capability before fetch',async()=>{
 const never=()=>{throw Error('unexpected network');};
 assert.equal((await createHandler({projectUrl:'https://prod.invalid',fetchImpl:never})(request({ticket}))).status,503);
 const h=createHandler({projectUrl:ARIA_DEV_URL,fetchImpl:never});
 assert.equal((await h(request({ticket},'https://prod.invalid'))).status,403);
 assert.equal((await h(request({ticket,owner:'other'}))).status,400);
 assert.equal((await h(request({ticket:'bad'}))).status,400);
 assert.equal((await h(request({ticket:'a'.repeat(600)}))).status,400);
});
test('ARIA DEV forwards only capability to fixed source and returns allowed fields',async()=>{
 const h=createHandler({projectUrl:ARIA_DEV_URL,fetchImpl:async(url,init)=>{
  assert.equal(url,SIMPLELIFE_DEV_URL+'/rest/v1/rpc/aria_dev_redeem_context_ticket');
  assert.deepEqual(JSON.parse(init.body),{p_ticket:ticket});assert.equal(init.headers.authorization,undefined);assert.equal(init.redirect,'error');
  return source({scope:'tasks',count:2,truncated:false,private:'must not forward'});
 }});
 const response=await h(request({ticket}));assert.equal(response.status,200);assert.equal(response.headers.get('cache-control'),'no-store');
 assert.deepEqual(await response.json(),{environment:'ARIA_DEV',mode:'read_only_context',model_inference:'disabled',scope:'tasks',count:2,truncated:false});
});
test('ARIA DEV fails closed on invalid/revoked and unavailable sources',async()=>{
 const make=result=>createHandler({projectUrl:ARIA_DEV_URL,fetchImpl:async()=>result});
 assert.equal((await make(source({},403))(request({ticket}))).status,403);
 assert.equal((await make(source({scope:'tasks',count:101,truncated:false}))(request({ticket}))).status,502);
 assert.equal((await make(source({scope:'tasks',count:2,truncated:true}))(request({ticket}))).status,502);
 assert.equal((await make(source({},500))(request({ticket}))).status,503);
});
