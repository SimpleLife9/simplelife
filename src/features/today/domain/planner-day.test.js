import test from 'node:test';
import assert from 'node:assert/strict';
import {agendaDayEvidence,summarizeDay} from './planner-day.js';
test('Agenda evidence includes cross-zone timed overlaps and flags recurrence uncertainty',()=>{
 const e=agendaDayEvidence({day:'2026-12-09',zone:'America/Havana',now:Date.parse('2026-12-10T01:00:00Z'),events:[{event_status:'confirmed',starts_at:'2026-12-10T00:30:00Z',ends_at:'2026-12-10T01:30:00Z'},{event_status:'confirmed',id:'series',recurrence_rule:{}},{event_status:'cancelled',temporal_kind:'all_day',start_date:'2026-12-09',end_date_exclusive:'2026-12-10'}],blocks:[{pattern_kind:'weekly'}]});
 assert.equal(e.commitments,1);assert.equal(e.occupied,true);assert.equal(e.unresolved,true);
});
test('summary counts completion by configured local day and labels current pending outcomes',()=>{
 const s=summarizeDay([{status:'completed',completed_at:'2026-12-10T01:00:00Z'},{status:'todo',completion_outcome:'partial_progress'},{status:'blocked'},{status:'todo',archived_at:'x'}],'2026-12-09','America/Havana');
 assert.deepEqual(s,{completed:1,partialOpen:1,blocked:1,pending:2});
});
