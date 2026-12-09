import {dateKeyInTimeZone} from '../../../lib/date-time.js';
const visible=row=>row&&!row.archived_at&&!row.deleted_at;
function overlapsDay(row,day,zone){
 if(row.temporal_kind==='all_day') return row.start_date<=day&&day<row.end_date_exclusive;
 const start=Date.parse(row.starts_at), end=Date.parse(row.ends_at);
 if(!Number.isFinite(start)||!Number.isFinite(end)||end<=start) return false;
 return dateKeyInTimeZone(new Date(start),zone)<=day&&day<=dateKeyInTimeZone(new Date(end-1),zone);
}
export function agendaDayEvidence({events=[],occurrences=[],schedules=[],blocks=[],day,zone='America/Havana',now=Date.now(),incomplete=false}){
 const activeEvents=events.filter(x=>visible(x)&&['confirmed','proposed','preparing'].includes(x.event_status));
 const parents=new Map(activeEvents.filter(x=>x.recurrence_rule).map(x=>[x.id,x]));
 const oneOff=activeEvents.filter(x=>!x.recurrence_rule&&overlapsDay(x,day,zone));
 const recurring=occurrences.filter(x=>parents.has(x.calendar_event_id)&&['scheduled','needs_review'].includes(x.occurrence_status)&&overlapsDay(x,day,zone));
 const reserved=schedules.filter(x=>['proposed','confirmed'].includes(x.schedule_status)&&overlapsDay(x,day,zone));
 const activeBlocks=blocks.filter(visible);
 const protectedOneOff=activeBlocks.filter(x=>x.pattern_kind==='one_off'&&overlapsDay(x,day,zone));
 const unresolved=Boolean(incomplete||parents.size||activeBlocks.some(x=>x.pattern_kind!=='one_off'));
 const occupied=[...oneOff,...recurring,...reserved,...protectedOneOff].some(x=>x.temporal_kind==='all_day'||(Date.parse(x.starts_at)<=now&&now<Date.parse(x.ends_at)));
 return {commitments:oneOff.length+recurring.length,reservations:reserved.length,protectedBlocks:protectedOneOff.length,occupied,unresolved};
}
export function summarizeDay(tasks,day,zone='America/Havana'){
 const rows=tasks.filter(x=>x&&!x.deleted_at);
 const completed=rows.filter(x=>x.status==='completed'&&Number.isFinite(Date.parse(x.completed_at))&&dateKeyInTimeZone(new Date(x.completed_at),zone)===day);
 const active=rows.filter(visible).filter(x=>!['completed','cancelled'].includes(x.status));
 return {completed:completed.length,partialOpen:active.filter(x=>x.completion_outcome==='partial_progress').length,blocked:active.filter(x=>x.status==='blocked').length,pending:active.length};
}
