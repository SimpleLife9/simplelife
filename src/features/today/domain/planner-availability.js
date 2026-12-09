import {dateKeyInTimeZone,addDaysToDateKey} from '../../../lib/date-time.js';
import {expandRecurrenceDates,validateRecurrenceRule} from '../../agenda/domain/recurrence.js';
const visible=x=>x&&!x.archived_at&&!x.deleted_at;
export const isActiveSeries=x=>visible(x)&&Boolean(x.recurrence_rule)&&['confirmed','proposed','preparing'].includes(x.event_status);
const isoWeekday=key=>new Date(key+'T12:00:00Z').getUTCDay()||7;
const clock=x=>String(x||'').slice(0,12);
export function verifyOccurrenceCoverage({events=[],occurrences=[],day,zone,now}){
 const keys=new Map(occurrences.map(x=>[x.occurrence_key,x]));
 const validStatuses=new Set(['scheduled','completed','cancelled','skipped','superseded','needs_review']);
 for(const series of events.filter(isActiveSeries)){
   const rule=validateRecurrenceRule(series.recurrence_rule);
   const localDay=rule.temporalKind==='all_day'?day:dateKeyInTimeZone(new Date(now),rule.timeZone);
   const offset=Number(series.recurrence_end_day_offset??0);
   if(!Number.isInteger(offset)||offset<0||offset>30)return false;
   // Timed series can straddle the viewer's local date in either direction.
   const buffer=rule.temporalKind==='all_day'?0:2;
   const first=[rule.startDate,series.recurrence_effective_from||rule.startDate,addDaysToDateKey(localDay,-offset-buffer)].sort().at(-1);
   const last=[series.recurrence_effective_through||'9999-12-31',addDaysToDateKey(localDay,buffer)].sort()[0];
   if(first>last)continue;
   const expected=expandRecurrenceDates({rule,seriesId:series.id,rangeStart:first,rangeEnd:last,maxOccurrences:500});
   for(const row of expected){
     const actual=keys.get(row.occurrenceKey);
     if(!actual||actual.calendar_event_id!==series.id||!validStatuses.has(actual.occurrence_status)||actual.occurrence_status==='needs_review')return false;
   }
 }
 return true;
}
export async function preparePlannerAgenda(snapshot,resolveBatch){
 const {events=[],occurrences=[],blocks=[],day,zone,now}=snapshot;
 if(snapshot.incomplete)return {...snapshot,recurrencePrepared:false,weeklyPrepared:false,expandedWeeklyBlocks:[]};
 const expandedWeeklyBlocks=[];
 let recurrencePrepared=false,weeklyPrepared=false;
 try{recurrencePrepared=verifyOccurrenceCoverage({events,occurrences,day,zone,now});}catch{/* unknown recurrence cannot certify a slot */}
 try{
   const requests=[];
   for(const block of blocks.filter(visible).filter(x=>x.pattern_kind==='weekly')){
     if(!Array.isArray(block.weekdays)||!block.time_zone||!block.start_time_local||!block.end_time_local)throw new Error('Invalid weekly block');
     const localDay=dateKeyInTimeZone(new Date(now),block.time_zone);
     for(let delta=-2;delta<=2;delta++){
       const date=addDaysToDateKey(localDay,delta);
       if((block.start_date&&date<block.start_date)||(block.end_date_exclusive&&date>=block.end_date_exclusive)||!block.weekdays.includes(isoWeekday(date)))continue;
       const endDate=block.ends_next_day?addDaysToDateKey(date,1):date;
       requests.push({block,range:{timeZone:block.time_zone,start:{localDateTime:date+'T'+clock(block.start_time_local),disambiguation:'earlier',gapStrategy:'next-valid'},end:{localDateTime:endDate+'T'+clock(block.end_time_local),disambiguation:'earlier',gapStrategy:'next-valid'}}});
     }
   }
   if(requests.length>500)throw new Error('Too many weekly occurrences');
   for(let i=0;i<requests.length;i+=25){
     const batch=requests.slice(i,i+25);
     const response=await resolveBatch(batch.map(x=>x.range));
     if(response?.authoritative!==true||response?.rulesSource!=='iana-tzdb'||response.results?.length!==batch.length)throw new Error('Missing authoritative ranges');
     for(let k=0;k<batch.length;k++){
       const row=response.results[k],wanted=batch[k];
       if(row.authoritative!==true||row.requestedTimeZone!==wanted.range.timeZone||row.start?.requestedLocalDateTime?.slice(0,16)!==wanted.range.start.localDateTime.slice(0,16)||row.end?.requestedLocalDateTime?.slice(0,16)!==wanted.range.end.localDateTime.slice(0,16)||!(Date.parse(row.endsAt)>Date.parse(row.startsAt)))throw new Error('Mismatched protected range');
       expandedWeeklyBlocks.push({...wanted.block,pattern_kind:'one_off',starts_at:row.startsAt,ends_at:row.endsAt});
     }
   }
   weeklyPrepared=true;
 }catch{/* leave weekly coverage false */}
 return {...snapshot,recurrencePrepared,weeklyPrepared,expandedWeeklyBlocks:weeklyPrepared?expandedWeeklyBlocks:[]};
}
