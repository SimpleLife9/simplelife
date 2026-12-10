import test from 'node:test';
import assert from 'node:assert/strict';
import {initialFocusState,focusStorageKey,decodeFocusState,focusTransition,elapsedAt,remainingAt,settleFocus,formatDuration} from './timer.js';
const start=(mode='focus',durationMs=10000)=>focusTransition(initialFocusState(),{type:'start',mode,id:'one',durationMs},1000);
test('cycle and task survive reload, pause and completion',()=>{
 const cycle={round:1,total:3,focus:25,rest:5,taskId:'task'};
 const active=focusTransition(initialFocusState(),{type:'start',mode:'focus',id:'cycle',durationMs:1000,taskId:'task',cycle},1000);
 const paused=focusTransition(active,{type:'pause'},1500);
 const restored=decodeFocusState(JSON.stringify(paused));
 const resumed=focusTransition(restored,{type:'resume'},3000);
 const [finished]=settleFocus(resumed,3500).history;
 assert.deepEqual(finished.cycle,cycle);
 assert.equal(finished.taskId,'task');
 assert.equal(finished.elapsedMs,1000);
});
test('countdown uses absolute timestamps, not tick count; completion is idempotent',()=>{
 const state=start();assert.equal(remainingAt(state.active,5000),6000);
 const done=settleFocus(state,50000);assert.equal(done.active,null);assert.equal(done.history[0].elapsedMs,10000);assert.equal(done.history[0].endedAt,11000);
 assert.equal(settleFocus(done,60000),done);assert.equal(done.history.length,1);
});
test('paused session does not count absence; resume and stop preserve elapsed',()=>{
 let s=start('stopwatch');s=focusTransition(s,{type:'pause'},4000);assert.equal(elapsedAt(s.active,20000),3000);
 s=focusTransition(s,{type:'resume'},21000);s=focusTransition(s,{type:'stop'},24000);assert.equal(s.history[0].elapsedMs,6000);assert.equal(s.history[0].outcome,'completed');
});
test('restore from JSON and isolate storage by profile; reject invalid state',()=>{
 const s=start('break');assert.deepEqual(decodeFocusState(JSON.stringify(s)),s);
 assert.notEqual(focusStorageKey('a'),focusStorageKey('b'));assert.throws(()=>decodeFocusState('{"version":2}'));
 assert.throws(()=>focusTransition(s,{type:'start',mode:'focus',id:'two',durationMs:2000},2000));
 assert.throws(()=>focusTransition(initialFocusState(),{type:'start',mode:'countdown',id:'bad',durationMs:0},1000));
});
test('manual interruption is distinct from completion; clock regressions never create negative elapsed',()=>{
 const s=start();assert.equal(elapsedAt(s.active,0),0);
 const stopped=focusTransition(s,{type:'stop'},2000);assert.equal(stopped.history[0].outcome,'stopped');
 assert.equal(formatDuration(1001,true),'00:00:02');assert.equal(formatDuration(3661000),'01:01:01');
});
