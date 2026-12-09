import {dateKeyInTimeZone} from '../../../lib/date-time.js';
const visible=row=>row&&!row.archived_at&&!row.deleted_at;
function overlapsDay(row,day,zone){
 if(row.temporal_kind==='all_day') return row.start_date<=day&&day<row.end_date_exclusive;
 const start=Date.parse(row.starts_at), end=Date.parse(row.ends_at);
 if(!Number.isFinite(start)||!Number.isFinite(end)||end<=start) return false;
 return dateKeyInTimeZone(new Date(start),zone)<=day&&day<=dateKeyInTimeZone(new Date(end-1),zone);
}
export function agendaDayEvidence({events=[],occurrences=[],schedules=[],blocks=[],day,zone='America/Havana',now=Date.now(),incomplete=false,recurrencePrepared=false,weeklyPrepared=false,expandedWeeklyBlocks=[]}){
 const activeEvents=events.filter(x=>visible(x)&&['confirmed','proposed','preparing'].includes(x.event_status));
 const parents=new Map(activeEvents.filter(x=>x.recurrence_rule).map(x=>[x.id,x]));
 const oneOff=activeEvents.filter(x=>!x.recurrence_rule&&overlapsDay(x,day,zone));
 const recurring=occurrences.filter(x=>parents.has(x.calendar_event_id)&&['scheduled','needs_review'].includes(x.occurrence_status)&&overlapsDay(x,day,zone));
 const reserved=schedules.filter(x=>['proposed','confirmed'].includes(x.schedule_status)&&overlapsDay(x,day,zone));
 const activeBlocks=[...blocks.filter(visible),...expandedWeeklyBlocks.filter(visible)];
 const protectedOneOff=activeBlocks.filter(x=>x.pattern_kind==='one_off'&&overlapsDay(x,day,zone));
 const unresolved=Boolean(incomplete||(parents.size&&!recurrencePrepared)||(activeBlocks.some(x=>x.pattern_kind!=='one_off')&&!weeklyPrepared)||recurring.some(x=>x.occurrence_status==='needs_review'));
 const occupied=[...oneOff,...recurring,...reserved,...protectedOneOff].some(x=>x.temporal_kind==='all_day'||(Date.parse(x.starts_at)<=now&&now<Date.parse(x.ends_at)));
 return {commitments:oneOff.length+recurring.length,reservations:reserved.length,protectedBlocks:protectedOneOff.length,occupied,unresolved};
}
export function summarizeDay(tasks,day,zone='America/Havana'){
 const rows=tasks.filter(x=>x&&!x.deleted_at);
 const completed=rows.filter(x=>x.status==='completed'&&Number.isFinite(Date.parse(x.completed_at))&&dateKeyInTimeZone(new Date(x.completed_at),zone)===day);
 const active=rows.filter(visible).filter(x=>!['completed','cancelled'].includes(x.status));
 return {completed:completed.length,partialOpen:active.filter(x=>x.completion_outcome==='partial_progress').length,blocked:active.filter(x=>x.status==='blocked').length,pending:active.length};
}

/** Find a contiguous free candidate inside a user-declared window, never a reservation.
 * Fail closed for unresolved recurring/weekly data, invalid timestamps or an incomplete query.
 */
export function suggestNextSlot({events=[],occurrences=[],schedules=[],blocks=[],day,zone='America/Havana',now=Date.now(),windowMinutes,durationMinutes,incomplete=false,recurrencePrepared=false,weeklyPrepared=false,expandedWeeklyBlocks=[]}){
 if(!Number.isInteger(windowMinutes)||windowMinutes<1||windowMinutes>1440||!Number.isInteger(durationMinutes)||durationMinutes<1||durationMinutes>windowMinutes)return null;
 const evidence=agendaDayEvidence({events,occurrences,schedules,blocks,day,zone,now,incomplete,recurrencePrepared,weeklyPrepared,expandedWeeklyBlocks});
 if(evidence.unresolved)return null;
 const start=Math.ceil(now/60000)*60000, end=now+windowMinutes*60000, duration=durationMinutes*60000;
 if(!Number.isFinite(start)||dateKeyInTimeZone(new Date(start),zone)!==day)return null;
 const activeParents=new Set(events.filter(x=>visible(x)&&x.recurrence_rule&&['confirmed','proposed','preparing'].includes(x.event_status)).map(x=>x.id));
 const active=[...events.filter(x=>visible(x)&&!x.recurrence_rule&&['confirmed','proposed','preparing'].includes(x.event_status)),...occurrences.filter(x=>activeParents.has(x.calendar_event_id)&&x.occurrence_status==='scheduled'),...schedules.filter(x=>['proposed','confirmed'].includes(x.schedule_status)),...blocks.filter(x=>visible(x)&&x.pattern_kind==='one_off'),...expandedWeeklyBlocks.filter(visible)];
 const intervals=[];
 for(const row of active){
   if(row.temporal_kind==='all_day'){
     if(overlapsDay(row,day,zone))return null;
     continue;
   }
   const a=Date.parse(row.starts_at), b=Date.parse(row.ends_at);
   if(!Number.isFinite(a)||!Number.isFinite(b)||b<=a)return null;
   if(a<end&&b>start)intervals.push([a,b]);
 }
 intervals.sort((a,b)=>a[0]-b[0]||a[1]-b[1]);
 let cursor=start;
 for(const [a,b] of intervals){
   if(cursor+duration<=a)break;
   if(b>cursor)cursor=Math.ceil(b/60000)*60000;
 }
 const finish=cursor+duration;
 if(finish>end||dateKeyInTimeZone(new Date(finish-1),zone)!==day)return null;
 return {startsAt:new Date(cursor).toISOString(),endsAt:new Date(finish).toISOString(),durationMinutes};
}
