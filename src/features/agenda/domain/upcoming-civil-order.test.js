import test from 'node:test';
import assert from 'node:assert/strict';
import {getUpcomingAgendaItems} from './upcoming.js';
const allDay=(id,start_date,end_date_exclusive)=>({id,title:id,temporal_kind:'all_day',event_status:'confirmed',start_date,end_date_exclusive});
const timed=(id,starts_at,ends_at)=>({id,title:id,temporal_kind:'fixed_instant',event_status:'confirmed',starts_at,ends_at});
test('UTC midnight must not put tomorrow before the current civil day in Havana',()=>{
 const now=Date.parse('2026-12-10T00:04:00Z');
 const events=[allDay('tomorrow','2026-12-10','2026-12-11'),allDay('today','2026-12-09','2026-12-10'),timed('ongoing','2026-12-09T23:00:00Z','2026-12-10T01:00:00Z'),timed('later-today','2026-12-10T02:00:00Z','2026-12-10T03:00:00Z'),timed('tomorrow-morning','2026-12-10T13:00:00Z','2026-12-10T14:00:00Z')];
 assert.deepEqual(getUpcomingAgendaItems({events,now,viewerTimeZone:'America/Havana',maxItems:10}).map(x=>x.id),['today','ongoing','later-today','tomorrow','tomorrow-morning']);
});
test('positive offset uses viewer date and all-day precedes timed events on the same future date',()=>{
 const now=Date.parse('2026-12-09T12:00:00Z');
 const events=[allDay('tomorrow','2026-12-10','2026-12-11'),timed('early-tomorrow','2026-12-09T23:00:00Z','2026-12-10T00:00:00Z'),timed('today','2026-12-09T13:00:00Z','2026-12-09T14:00:00Z')];
 assert.deepEqual(getUpcomingAgendaItems({events,now,viewerTimeZone:'Asia/Tokyo'}).map(x=>x.id),['today','tomorrow','early-tomorrow']);
});
