import test from 'node:test';
import assert from 'node:assert/strict';
import {executionPatch,executionIntent,executeTaskTransition} from './planner-execution.js';
const task={id:'t',owner_user_id:'owner',status:'todo',updated_at:'2026-12-09T10:00:00Z'};
test('execution outcomes preserve domain status separation',()=>{
 assert.equal(executionPatch(task,'start').status,'in_progress');
 const active={...task,status:'in_progress'};
 assert.equal(executionPatch(active,'pause').status,'todo');
 assert.equal(executionPatch(active,'partial').completion_outcome,'partial_progress');
 assert.equal(executionPatch(active,'block').status,'blocked');
 assert.equal(executionPatch(active,'cancel').completion_outcome,'no_longer_applicable');
 assert.deepEqual(executionPatch(active,'complete','now'),{status:'completed',completion_outcome:'complete',completed_at:'now'});
 assert.throws(()=>executionPatch({...task,status:'completed'},'start'));
 assert.throws(()=>executionPatch({...task,archived_at:'yes'},'start'));
});
test('execution RPC sends owner-validated intent and verifies receipt',async()=>{
 const intent=executionIntent(task,'owner','start',null,'receipt');
 let sent;
 const client={rpc:async(name,args)=>{sent={name,args};return {data:'receipt'};}};
 assert.equal(await executeTaskTransition(client,task,'owner','start',null,intent),'receipt');
 assert.equal(sent.name,'record_planner_execution');
 assert.equal(sent.args.p_expected_updated_at,task.updated_at);
 await assert.rejects(executeTaskTransition({rpc:async()=>({error:{code:'40001'}})},task,'owner','start',null,intent),/cambió/);
 assert.throws(()=>executionIntent({...task,updated_at:null},'owner','start'),/versión/);
 assert.throws(()=>executionIntent(task,'another','start'));
});
