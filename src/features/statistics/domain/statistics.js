import {addDaysToDateKey,dateKeyInTimeZone} from '../../../lib/date-time.js';
import {resolveLocalDateTime} from '../../agenda/domain/temporal.js';
import {habitOnDay} from '../../habits/domain/habits.js';
const validDate=s=>/^\d{4}-\d{2}-\d{2}$/.test(s||'')&&Number.isFinite(Date.parse(s+'T00:00:00Z'));
export function periodBounds(kind,day,zone){
 if(!validDate(day))throw Error('Fecha inválida');
 const [y,m]=day.split('-').map(Number);
 const date=new Date(day+'T12:00:00Z');
 const key=(year,month)=>String(year).padStart(4,'0')+'-'+String(month).padStart(2,'0')+'-01';
 let start=day,end=addDaysToDateKey(day,1);
 if(kind==='week'){start=addDaysToDateKey(day,-((date.getUTCDay()+6)%7));end=addDaysToDateKey(start,7);}
 else if(kind==='month'){start=key(y,m);end=m===12?key(y+1,1):key(y,m+1);}
 else if(kind==='annual'){start=key(y,1);end=key(y+1,1);}
 else if(kind!=='day')throw Error('Periodo inválido');
 const instant=d=>Date.parse(resolveLocalDateTime({localDateTime:d+'T00:00:00',timeZone:zone}).instant);
 return {start,end,from:instant(start),to:instant(end)};
}
const byDate=(x,p)=>typeof x==='string'&&x>=p.start&&x<p.end;
const byInstant=(x,p)=>{const t=Date.parse(x);return t>=p.from&&t<p.to;};
const visible=t=>!t.archived_at&&!t.deleted_at;
const open=t=>visible(t)&&['todo','in_progress','blocked'].includes(t.status);
const unique=rows=>new Set(rows.map(x=>x.task_id));
const groupBy=(rows,key)=>{const map=new Map();for(const row of rows){const k=key(row);if(!map.has(k))map.set(k,[]);map.get(k).push(row);}return map;};
export function executionTime(events,attributions,period,now){
 const intervals=[],byTask=groupBy(events,x=>x.task_id),map=new Map(attributions.map(x=>[x.id,x]));let openIntervals=0,unpaired=0;
 for(const [taskId,rows] of byTask){
  let start=null;const ordered=[...rows].sort((a,b)=>Date.parse(a.occurred_at)-Date.parse(b.occurred_at)||String(a.id).localeCompare(String(b.id)));
  for(const row of ordered){
   const t=Date.parse(row.occurred_at);if(!Number.isFinite(t)||t>now)continue;
   if(row.action==='start'){if(start!==null){if(t>=period.from&&start<period.to)unpaired++;}start=t;continue;}
   if(start===null){if(t>=period.from&&t<period.to)unpaired++;continue;}
   const a=Math.max(start,period.from),b=Math.min(t,period.to,now);start=null;
   if(b>a){const attr=map.get(taskId);intervals.push({taskId,a,b,area:attr?.area_count===1?attr.area_id:attr?.area_count>1?'ambiguous':'unassigned'});}
  }
  if(start!==null&&start<period.to&&now>period.from)openIntervals++;
 }
 const changes=intervals.flatMap((x,i)=>[{at:x.a,i,delta:1},{at:x.b,i,delta:-1}]).sort((a,b)=>a.at-b.at||a.delta-b.delta);
 const active=new Set(),areas={};let total=0,overlap=0,previous=changes[0]?.at??0;
 for(const c of changes){
  const elapsed=c.at-previous;
  if(active.size&&elapsed>0){total+=elapsed;const areaSet=new Set([...active].map(i=>intervals[i].area));const area=areaSet.size===1?[...areaSet][0]:'ambiguous';areas[area]=(areas[area]||0)+elapsed;if(active.size>1)overlap+=elapsed;}
  if(c.delta===1)active.add(c.i);else active.delete(c.i);previous=c.at;
 }
 const minutes=n=>Math.round(n/60000*100)/100;
 return {minutes:minutes(total),overlapMinutes:minutes(overlap),areas:Object.fromEntries(Object.entries(areas).map(([k,v])=>[k,minutes(v)])),openIntervals,unpaired};
}
export function summarizeHabits(habits,revisions,logs,period,now){
 const defs=groupBy(revisions,x=>x.habit_id),byHabit=groupBy(logs,x=>x.habit_id);
 const counts={planned:0,done:0,partial:0,missed:0,exception:0,unknown:0,unplannedDone:0,minutes:0};
 for(const h of habits){
  const today=dateKeyInTimeZone(new Date(now),h.time_zone);const latest=new Map();
  for(const row of byHabit.get(h.id)||[])if(!latest.has(row.day)||latest.get(row.day).revision<row.revision)latest.set(row.day,row);
  const history=[...(defs.get(h.id)||[])].sort((a,b)=>a.effective_on.localeCompare(b.effective_on)||a.version-b.version);
  let index=0,revision=null;
  for(let day=period.start;day<period.end&&day<=today;day=addDaysToDateKey(day,1)){
   while(index<history.length&&history[index].effective_on<=day)revision=history[index++];
   const entry=latest.get(day),definition=revision?habitOnDay(h,[revision],day):null;
   const scheduled=entry?entry.scheduled:definition?.scheduled??false;
   const state=entry?.outcome??(scheduled?'unknown':'not_scheduled');
   if(scheduled){counts.planned++;if(Object.hasOwn(counts,state)&&['done','partial','missed','exception','unknown'].includes(state))counts[state]++;}
   else if(state==='done')counts.unplannedDone++;
   if(entry&&['done','partial'].includes(state)&&Number.isFinite(Number(entry.duration_minutes))&&entry.duration_minutes!=null)counts.minutes+=Number(entry.duration_minutes);
  }
 }
 const expected=counts.planned-counts.exception;const observed=counts.done+counts.partial+counts.missed;
 return {...counts,observed,coverage:expected?observed/expected:null,observedRate:observed?counts.done/observed:null};
}
export function statisticsSummary({tasks=[],events=[],deferrals=[],habits=[],revisions=[],logs=[],attributions=[],nodes=[],criteria=[],calendar=[],occurrences=[],schedules=[],period,now=Date.now(),zone='America/Havana'}){
 const today=dateKeyInTimeZone(new Date(now),zone);
 const outcomes=events.filter(e=>byInstant(e.occurred_at,period)&&Date.parse(e.occurred_at)<=now);
 const completed=unique(outcomes.filter(e=>e.action==='complete'));
 for(const t of tasks)if(t.completion_outcome==='complete'&&t.completed_at&&byInstant(t.completed_at,period)&&Date.parse(t.completed_at)<=now)completed.add(t.id);
 const delayed=deferrals.filter(e=>byInstant(e.occurred_at,period)&&Date.parse(e.occurred_at)<=now);
 const postponed=unique(delayed);
 const current=tasks.filter(open);
 const overdue=current.filter(t=>t.due_at?Date.parse(t.due_at)<now:t.due_date&&t.due_date<today);
 const recurrenceMaster=new Map(calendar.map(e=>[e.id,e]));
 const overlapping=e=>e.temporal_kind==='all_day'?e.start_date<period.end&&e.end_date_exclusive>period.start:Date.parse(e.starts_at)<period.to&&Date.parse(e.ends_at)>period.from;
 const commitments=calendar.filter(e=>visible(e)&&!e.recurrence_rule&&['confirmed','finished'].includes(e.event_status)&&overlapping(e)).length+
 occurrences.filter(e=>{const master=recurrenceMaster.get(e.calendar_event_id);return master&&visible(master)&&['confirmed','finished'].includes(master.event_status)&&['scheduled','completed'].includes(e.occurrence_status)&&overlapping(e);}).length;
 const reserved=schedules.filter(s=>['confirmed','elapsed'].includes(s.schedule_status)&&overlapping(s)).length;
 const resultNodes=nodes.filter(n=>!n.unavailable&&n.entity_type!=='task'&&n.status!=='cancelled');
 return {completed:completed.size,partial:unique(outcomes.filter(e=>e.action==='partial')).size,blockedEvents:unique(outcomes.filter(e=>e.action==='block')).size,postponed:postponed.size,postponementEvents:delayed.length,currentPending:current.length,currentBlocked:current.filter(t=>t.status==='blocked').length,currentOverdue:overdue.length,commitments,reserved,
 habit:summarizeHabits(habits,revisions,logs,period,now),time:executionTime(events,attributions,period,now),
 results:['goal','subgoal','project','milestone'].map(kind=>({kind,total:resultNodes.filter(n=>n.entity_type===kind).length,completed:resultNodes.filter(n=>n.entity_type===kind&&n.satisfied).length})),
 criteria:{active:criteria.filter(c=>c.status==='active').length,satisfied:criteria.filter(c=>c.status==='active'&&c.criterion_state==='satisfied').length,review:criteria.filter(c=>c.criterion_state==='review').length},
 repeated:[...groupBy(delayed,x=>x.task_id)].filter(([,rows])=>rows.length>1).map(([id,rows])=>({id,count:rows.length,title:tasks.find(t=>t.id===id)?.action||'Tarea no disponible'}))
 };
}
export const pressureDefaults={enabled:false,warning_count:2,pressure_count:4,intervention_count:6,deferral_limit:3,pause_until:null};
export function pressureAssessment(preference,tasks,deferrals,now=Date.now(),zone='America/Havana'){
 const p=preference||pressureDefaults;
 if(!p.enabled)return {level:'disabled',count:0,signals:[]};
 if(p.pause_until&&Date.parse(p.pause_until)>now)return {level:'paused',count:0,signals:[]};
 const today=dateKeyInTimeZone(new Date(now),zone),recentStart=Date.parse(resolveLocalDateTime({localDateTime:addDaysToDateKey(today,-6)+'T00:00:00',timeZone:zone}).instant);
 const recent=deferrals.filter(e=>Date.parse(e.occurred_at)>=recentStart&&Date.parse(e.occurred_at)<=now),counts=groupBy(recent,x=>x.task_id);
 const distinct=new Map(tasks.filter(open).map(t=>[t.id,t]));
 const signals=[...distinct.values()].flatMap(t=>{const postponed=counts.get(t.id)?.length||0,overdue=!!(t.due_at?Date.parse(t.due_at)<now:t.due_date&&t.due_date<today);return overdue||postponed>=p.deferral_limit?[{id:t.id,title:t.action,overdue,postponed}]:[];});
 const count=signals.length;return {count,signals,level:count>=p.intervention_count?'intervention':count>=p.pressure_count?'pressure':count>=p.warning_count?'warning':'normal'};
}

/** Observed signals suggest questions, never a diagnosis or automatic consequence. */
export function pressureQuestions(assessment,deferralLimit){
 if(!assessment||!['warning','pressure','intervention'].includes(assessment.level))return [];
 const repeated=assessment.signals.filter(s=>s.postponed>=deferralLimit);
 const overdue=assessment.signals.filter(s=>s.overdue);
 const questions=[];
 if(repeated.length)questions.push({key:'repeated',text:'¿La duración, la dificultad o la prioridad necesitan revisión?',count:repeated.length});
 if(overdue.length)questions.push({key:'overdue',text:'¿Faltó tiempo, claridad, recursos o surgió un imprevisto?',count:overdue.length});
 if(assessment.level==='pressure'||assessment.level==='intervention')questions.push({key:'capacity',text:'¿Conviene reducir compromisos o reservar tiempo para descansar?',count:null});
 return questions;
}
export const recoverySuggestions=Object.freeze({
 time:'Revisar la duración y elegir un siguiente paso más pequeño.',
 resources:'Identificar el recurso que falta y decidir si conviene solicitarlo.',
 clarity:'Aclarar el resultado esperado y el primer paso concreto.',
 priority:'Revisar si el compromiso sigue siendo prioritario.',
 rest:'Reservar un descanso y revisar los compromisos con calma.',
 unexpected:'Revisar la disponibilidad y reorganizar solo lo necesario.',
 other:'Definir una medida pequeña, voluntaria y reversible.',
 unknown:'Identificar qué cambió antes de elegir una medida.'
});
export function pressureDisplayAssessment(localExit,available,preference,tasks,deferrals,now,zone){
 if(localExit)return {level:'disabled',count:0,signals:[]};
 return available?pressureAssessment(preference,tasks,deferrals,now,zone):null;
}
