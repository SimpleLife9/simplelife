import test from 'node:test';
import assert from 'node:assert/strict';
import {habitCalendar,habitStats,latestHabitLog,habitPattern} from './habits.js';
test('historical frequency and corrections remain independent of current configuration',()=>{
 const h={id:'h'},revs=[{habit_id:'h',version:1,effective_on:'2026-12-01',snapshot:{status:'active',weekdays:[1,2,3,4,5,6,7]}},{habit_id:'h',version:2,effective_on:'2026-12-04',snapshot:{status:'paused',weekdays:[1]}}];
 const logs=[{habit_id:'h',day:'2026-12-02',revision:1,scheduled:true,outcome:'partial'},{habit_id:'h',day:'2026-12-02',revision:2,scheduled:true,outcome:'done'},{habit_id:'h',day:'2026-12-03',revision:1,scheduled:true,outcome:'exception'}];
 const c=habitCalendar(h,revs,logs,'2026-12-05',5);assert.equal(c[0].state,'unknown');assert.equal(c[1].state,'done');assert.equal(c[3].state,'not_scheduled');assert.equal(latestHabitLog(logs,'h','2026-12-02').revision,2);
 const s=habitStats(c);assert.equal(s.planned,3);assert.equal(s.done,1);assert.equal(s.exception,1);assert.equal(s.unknown,1);assert.equal(s.streak,1);assert.equal(s.uncertain,true);
});
test('empty data is unknown, not success or failure',()=>{assert.equal(habitStats([]).rate,null);assert.equal(habitStats([]).coverage,null);});

test('pattern requires multiple observed days; exceptions and unknown are not failures',()=>{
 const unknown=Array.from({length:15},()=>({scheduled:true,state:'unknown'}));
 assert.equal(habitPattern(unknown),null);
 const observed=Array.from({length:7},(_,i)=>({scheduled:true,state:i<3?'partial':'done'}));
 assert.equal(habitPattern(observed).difficult,3);
 assert.equal(habitPattern(observed.map(x=>({...x,state:'exception'}))),null);
});
