import test from 'node:test';
import assert from 'node:assert/strict';
import { proposeFocus } from './planner.js';
const task=(id,extra={})=>({id,status:'todo',priority:3,estimated_duration_minutes:20,...extra});
test('one focus and two next, deterministic, excludes ineligible',()=>{
 const tasks=[task('d'),task('c'),task('b'),task('a',{priority:1}),task('x',{status:'blocked'}),task('y',{status:'completed'}),task('z',{archived_at:'yes'}),task('w',{deleted_at:'yes'}),task('v',{status:'cancelled'})];
 const p=proposeFocus({tasks,today:'2026-12-09'});
 assert.equal(p.focus.task.id,'a');assert.deepEqual(p.next.map(x=>x.task.id),['b','c']);
 assert.deepEqual(p.deferred,['d']);
});
test('confirmed active goal relation is evidence, not an invented score',()=>{
 const p=proposeFocus({tasks:[task('a'),task('b')],goals:[{id:'g',status:'active'}],contributionRelations:[{task_id:'b',goal_id:'g',relation_status:'confirmed'}]});
 assert.equal(p.focus.task.id,'b');assert.ok(p.focus.reason.includes('Vinculada a una meta activa'));
});
test('capacity is cumulative, unknown durations are not guessed',()=>{
 const p=proposeFocus({tasks:[task('a',{estimated_duration_minutes:40}),task('b',{estimated_duration_minutes:null}),task('c'),task('d')],capacityMinutes:40});
 assert.equal(p.focus.task.id,'a');assert.equal(p.next.length,0);assert.equal(p.remainingMinutes,0);
 assert.deepEqual(p.deferred,['b','c','d']);
});
test('zero capacity and explicit exclusions cannot create a focus',()=>{
 assert.equal(proposeFocus({tasks:[task('a')],capacityMinutes:0}).focus,null);
 assert.equal(proposeFocus({tasks:[task('a')],excludedIds:['a']}).focus,null);
});
test('does not mutate inputs or invent unavailable criteria',()=>{
 const input=Object.freeze(task('a'));const p=proposeFocus({tasks:Object.freeze([input])});
 assert.equal(p.focus.task,input);assert.match(p.limitations.join(' '),/no se infieren/);
});
