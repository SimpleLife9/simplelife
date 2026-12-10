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

test('confirmed current reservation, confirmed project impact, selected area and criteria are explicit',()=>{
 const tasks=[task('a',{priority:1}),task('b',{priority:3}),task('c',{priority:2})];
 const now=Date.parse('2026-12-09T12:00:00Z');
 const p=proposeFocus({tasks,today:'2026-12-09',now,schedules:[{task_id:'b',schedule_status:'confirmed',starts_at:'2026-12-09T11:00:00Z',ends_at:'2026-12-09T13:00:00Z'}],goals:[{id:'g',status:'active',life_area_id:'area'}],projects:[{id:'p',status:'active'}],taskProjectLinks:[{task_id:'c',project_id:'p'}],contributionRelations:[{project_id:'p',goal_id:'g',relation_status:'confirmed'}],preferredAreaId:'area'});
 assert.equal(p.focus.task.id,'b');assert.equal(Object.keys(p.focus.criteria).length,6);
 assert.ok(p.next.find(x=>x.task.id==='c').criteria.equilibrio.includes('explícitamente'));
});

test('confirmed prerequisite blocks a higher priority; suggested relation never blocks',()=>{
 const tasks=[task('a',{priority:1}),task('b',{priority:2})];
 const p=proposeFocus({tasks,today:'2026-12-09',dependencyStates:{a:{status:'blocked'},b:{status:'recommended'}}});
 assert.equal(p.focus.task.id,'b');assert.ok(p.deferred.includes('a'));assert.match(p.focus.criteria.dependencias,/sugerencias/);
});
