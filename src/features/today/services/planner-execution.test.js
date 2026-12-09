import test from 'node:test';
import assert from 'node:assert/strict';
import {executionPatch,executeTaskTransition} from './planner-execution.js';
const task={id:'t',status:'todo',updated_at:'2026-12-09T10:00:00Z'};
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
test('write requires owner, original version and exactly one returned row',async()=>{
 const calls=[];
 const q={update(v){calls.push(['update',v]);return q;},eq(...v){calls.push(v);return q;},is(...v){calls.push(v);return q;},select(){return Promise.resolve({data:[]});}};
 await assert.rejects(executeTaskTransition({from:()=>q},task,'owner','start'),/cambió/);
 assert.ok(calls.some(x=>x[0]==='owner_user_id'&&x[1]==='owner'));
 assert.ok(calls.some(x=>x[0]==='updated_at'&&x[1]===task.updated_at));
 await assert.rejects(executeTaskTransition({from:()=>q},{...task,updated_at:null},'owner','start'),/versión/);
});
