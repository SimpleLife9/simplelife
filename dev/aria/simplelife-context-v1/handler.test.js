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
test('model job requires a redeemed QA count and calls only the scoped ARIA runtime route',async()=>{
 const calls=[];
 const h=createHandler({projectUrl:ARIA_DEV_URL,serviceKey:'dev-test-key',fetchImpl:async(url,init)=>{
  calls.push({url,init});
  if(calls.length===1)return source({scope:'tasks',count:3,truncated:false,private:'discard'});
  return source({environment:'ARIA_DEV',route:'simplelife_dev_count_only',status:'queued',id:'11111111-1111-4111-8111-111111111111'});
 }});
 const response=await h(request({ticket,mode:'infer'}));
 assert.equal(response.status,202);
 assert.deepEqual(await response.json(),{environment:'ARIA_DEV',mode:'local_count_inference',model_inference:'pending',scope:'tasks',count:3,job_id:'11111111-1111-4111-8111-111111111111'});
 assert.equal(calls.length,2);
 assert.equal(calls[0].url,SIMPLELIFE_DEV_URL+'/rest/v1/rpc/aria_dev_redeem_context_ticket');
 assert.equal(calls[1].url,ARIA_DEV_URL+'/functions/v1/aria-execution-runtime-v1');
 assert.equal(calls[1].init.headers.authorization,'Bearer dev-test-key');
 assert.equal(calls[1].init.headers['x-sl10-local-operation'],'create');
 const body=JSON.parse(calls[1].init.body);
 assert.deepEqual(Object.keys(body).sort(),['authorization','count','policy','route','scope','ticket_hash','truncated']);
 assert.equal(body.count,3);assert.equal(body.scope,'tasks');assert.equal(body.truncated,false);
 assert.equal(body.policy.tool_use,false);assert.equal(body.authorization.risk_class,'READ');
 assert.match(body.ticket_hash,/^[0-9a-f]{64}$/);
 assert.equal(JSON.stringify(body).includes(ticket),false);
});
test('status and cancel stay bound to the original capability without redeeming it again',async()=>{
 const calls=[];
 const h=createHandler({projectUrl:ARIA_DEV_URL,serviceKey:'dev-test-key',fetchImpl:async(url,init)=>{
  calls.push({url,init});return source({status:init.headers['x-sl10-local-operation']==='cancel'?'canceled':'claimed',count:3,answer:null,accepted:null});
 }});
 const job_id='11111111-1111-4111-8111-111111111111';
 for(const mode of ['status','cancel']){
  const response=await h(request({ticket,mode,job_id}));
  assert.equal(response.status,200);
  const data=await response.json();assert.equal(data.environment,'ARIA_DEV');
  assert.equal(data.mode,'local_count_inference');
 }
 assert.equal(calls.length,2);
 assert.ok(calls.every(call=>call.url===ARIA_DEV_URL+'/functions/v1/aria-execution-runtime-v1'));
 assert.equal(JSON.parse(calls[0].init.body).ticket_hash,JSON.parse(calls[1].init.body).ticket_hash);
 assert.equal((await createHandler({projectUrl:ARIA_DEV_URL,fetchImpl:()=>{throw Error('network')}})(request({ticket,mode:'status',job_id}))).status,503);
});

