import test from 'node:test';
import assert from 'node:assert/strict';
import {preparePlannerAgenda} from './planner-availability.js';
import {suggestNextSlot} from './planner-day.js';
test('weekly protected time uses authoritative resolved intervals, including overlaps',async()=>{
 const now=Date.parse('2026-12-09T10:00:00Z');
 const base={events:[],occurrences:[],schedules:[],blocks:[{id:'weekly',pattern_kind:'weekly',time_zone:'UTC',weekdays:[3],start_date:'2026-12-01',start_time_local:'10:00:00',end_time_local:'11:00:00',ends_next_day:false}],day:'2026-12-09',zone:'UTC',now};
 const out=await preparePlannerAgenda(base,async ranges=>({authoritative:true,rulesSource:'iana-tzdb',results:ranges.map(r=>({authoritative:true,requestedTimeZone:r.timeZone,start:{requestedLocalDateTime:r.start.localDateTime},end:{requestedLocalDateTime:r.end.localDateTime},startsAt:r.start.localDateTime+'Z',endsAt:r.end.localDateTime+'Z'}))}));
 assert.equal(out.weeklyPrepared,true);
 const slot=suggestNextSlot({...out,windowMinutes:120,durationMinutes:30});
 assert.equal(slot.startsAt,'2026-12-09T11:00:00.000Z');
 const failed=await preparePlannerAgenda(base,async()=>({authoritative:false}));
 assert.equal(suggestNextSlot({...failed,windowMinutes:120,durationMinutes:30}),null);
});
test('verified recurring occurrence is occupied, unknown review remains fail-closed',()=>{
 const base={day:'2026-12-09',zone:'UTC',now:Date.parse('2026-12-09T10:00:00Z'),windowMinutes:120,durationMinutes:30,events:[{id:'s',event_status:'confirmed',recurrence_rule:{}}],recurrencePrepared:true,occurrences:[{calendar_event_id:'s',occurrence_status:'scheduled',temporal_kind:'fixed_instant',starts_at:'2026-12-09T10:00:00Z',ends_at:'2026-12-09T11:00:00Z'}]};
 assert.equal(suggestNextSlot(base).startsAt,'2026-12-09T11:00:00.000Z');
 assert.equal(suggestNextSlot({...base,recurrencePrepared:false}),null);
 assert.equal(suggestNextSlot({...base,occurrences:[{...base.occurrences[0],occurrence_status:'needs_review'}]}),null);
});
