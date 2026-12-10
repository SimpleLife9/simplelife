import test from 'node:test';import assert from 'node:assert/strict';import {periodBounds,executionTime,summarizeHabits,statisticsSummary,pressureAssessment,pressureDisplayAssessment,pressureQuestions,recoverySuggestions} from './statistics.js';
const now=Date.parse('2026-12-10T04:00:00Z');
const day=periodBounds('day','2026-12-09','America/Havana');
test('civil day and weeks use exact local dates, with DST bounds',()=>{assert.equal(new Date(day.from).toISOString(),'2026-12-09T05:00:00.000Z');assert.equal(periodBounds('week','2026-12-09','UTC').start,'2026-12-07');assert.equal(periodBounds('month','2026-12-09','UTC').end,'2027-01-01');assert.equal(periodBounds('annual','2026-12-09','UTC').end,'2027-01-01');assert.equal(periodBounds('day','2026-03-08','America/New_York').to-periodBounds('day','2026-03-08','America/New_York').from,23*3600000);});
test('elapsed execution is clipped and overlapping tasks counted once, not attributed twice',()=>{const ev=(task_id,action,occurred_at)=>({task_id,action,occurred_at,id:task_id+action});const r=executionTime([ev('a','start','2026-12-09T05:00Z'),ev('a','complete','2026-12-09T06:00Z'),ev('b','start','2026-12-09T05:30Z'),ev('b','pause','2026-12-09T06:30Z'),ev('c','start','2026-12-09T07:00Z')],[{id:'a',area_count:1,area_id:'x'},{id:'b',area_count:1,area_id:'y'}],day,now);assert.equal(r.minutes,90);assert.equal(r.overlapMinutes,30);assert.deepEqual(r.areas,{x:30,ambiguous:30,y:30});assert.equal(r.openIntervals,1);});
test('habit missing is unknown, corrections use latest revision, planned exceptions excluded from coverage',()=>{const h={id:'h',time_zone:'America/Havana'},rev={habit_id:'h',version:1,effective_on:'2026-12-08',snapshot:{status:'active',weekdays:[1,2,3,4,5,6,7]}};const p=periodBounds('week','2026-12-09','America/Havana');const r=summarizeHabits([h],[rev],[{habit_id:'h',day:'2026-12-08',revision:1,scheduled:true,outcome:'missed'},{habit_id:'h',day:'2026-12-08',revision:2,scheduled:true,outcome:'done'}],p,now);assert.equal(r.planned,2);assert.equal(r.done,1);assert.equal(r.unknown,1);assert.equal(r.missed,0);assert.equal(r.coverage,.5);});
test('unique task IDs prevent duplicated completion and reschedule counts; pressure is opt-in and pausable',()=>{const t={id:'a',action:'A',status:'todo',due_date:'2026-12-08'},e={task_id:'a',action:'complete',occurred_at:'2026-12-09T07:00Z'};const d={task_id:'a',occurred_at:e.occurred_at};const r=statisticsSummary({tasks:[{...t,completed_at:e.occurred_at,completion_outcome:'complete'}],events:[e,e],deferrals:[d,d],period:day,now});assert.equal(r.completed,1);assert.equal(r.postponed,1);assert.equal(r.postponementEvents,2);assert.equal(pressureAssessment(null,[t],[d],now).level,'disabled');const p={enabled:true,warning_count:1,pressure_count:2,intervention_count:3,deferral_limit:1};assert.equal(pressureAssessment(p,[t],[d],now).count,1);assert.equal(pressureAssessment({...p,pause_until:'2026-12-11T00:00Z'},[t],[d],now).level,'paused');});

test('SL07 four levels, unique tasks, exclusions and civil seven-day window',()=>{
 const zone='UTC', p={enabled:true,warning_count:1,pressure_count:2,intervention_count:3,deferral_limit:2};
 const task=(id,overdue=true)=>({id,action:id,status:'todo',due_date:overdue?'2026-12-08':'2026-12-15'});
 const a=task('a'),b=task('b'),c=task('c',false),old={task_id:'c',occurred_at:'2026-12-02T23:59Z'},recent={task_id:'c',occurred_at:'2026-12-04T00:00Z'};
 assert.equal(pressureAssessment(p,[],[],now,zone).level,'normal');
 assert.equal(pressureAssessment(p,[a,a],[],now,zone).level,'warning');
 assert.equal(pressureAssessment(p,[a,b],[],now,zone).level,'pressure');
 assert.equal(pressureAssessment(p,[a,b,c],[old,recent],now,zone).level,'pressure');
 const result=pressureAssessment(p,[a,b,c,{...task('d'),status:'done'},{...task('e'),archived_at:'2026-12-01'}],[recent,{...recent,occurred_at:'2026-12-05T01:00Z'}],now,zone);
 assert.equal(result.level,'intervention');assert.equal(result.count,3);
 assert.deepEqual(pressureQuestions(result,2).map(q=>q.key),['repeated','overdue','capacity']);
 assert.equal(pressureQuestions({level:'normal',signals:[]},2).length,0);
 assert.match(recoverySuggestions.rest,/descanso/);
});
test('SL07 local emergency exit overrides active or unavailable data and never invents normality',()=>{
 const p={enabled:true,warning_count:1,pressure_count:2,intervention_count:3,deferral_limit:1};
 const tasks=[{id:'a',action:'A',status:'todo',due_date:'2026-12-08'}];
 assert.equal(pressureDisplayAssessment(false,false,p,tasks,[],now,'UTC'),null);
 assert.equal(pressureDisplayAssessment(false,true,p,tasks,[],now,'UTC').level,'warning');
 assert.deepEqual(pressureDisplayAssessment(true,false,p,tasks,[],now,'UTC'),{level:'disabled',count:0,signals:[]});
 assert.deepEqual(pressureDisplayAssessment(true,true,p,tasks,[],now,'UTC'),{level:'disabled',count:0,signals:[]});
 assert.equal(pressureDisplayAssessment(false,true,{...p,pause_until:'2026-12-11T00:00Z'},tasks,[],now,'UTC').level,'paused');
});
