import test from 'node:test';
import assert from 'node:assert/strict';
import {dailyPlanIntent,appendDailyPlan} from './daily-plan.js';
const base={ownerId:'owner',day:'2026-12-09',id:'id',decision:'accepted',taskIds:['a','b'],capacity:60};
test('daily plan decisions validate owner/date/revision and unique selection',()=>{
 const first=dailyPlanIntent(base);
 assert.equal(first.revision,1);
 assert.equal(first.focus_task_id,'a');
 assert.equal(first.later_task_id,null);
 assert.equal(dailyPlanIntent({...base,id:'next',previous:first,decision:'closed',taskIds:[]}).revision,2);
 assert.throws(()=>dailyPlanIntent({...base,taskIds:['a','a']}));
 assert.throws(()=>dailyPlanIntent({...base,taskIds:[]}));
 assert.throws(()=>dailyPlanIntent({...base,previous:{...first,owner_user_id:'other'}}));
 assert.throws(()=>dailyPlanIntent({...base,decision:'rest'}));
});
test('exact retry reconciles, different revision cannot overwrite',async()=>{
 const intent=dailyPlanIntent(base);
 const fake=(existing)=>({from:()=>({insert:()=>({select:()=>({single:async()=>({error:{code:'23505'}})})}),select:()=>({eq:()=>({eq:()=>({maybeSingle:async()=>({data:existing})})})})})});
 assert.deepEqual(await appendDailyPlan(fake(intent),intent),intent);
 await assert.rejects(appendDailyPlan(fake(null),intent),/cambió/);
});
