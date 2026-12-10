import {addDaysToDateKey,dateKeyInTimeZone} from '../../../lib/date-time.js';
export const outcomes={done:'Realizado',partial:'Parcial',missed:'No realizado',exception:'Excepción / descanso',not_scheduled:'No programado'};
export const weekdays=['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'];
export const isoWeekday=day=>new Date(day+'T12:00:00Z').getUTCDay()||7;
export function habitOnDay(habit,revisions,day){
 const revision=revisions.filter(x=>x.habit_id===habit.id&&x.effective_on<=day).sort((a,b)=>b.effective_on.localeCompare(a.effective_on)||b.version-a.version)[0];
 if(!revision)return null;
 const row=revision.snapshot;
 return {version:revision.version,scheduled:row.status==='active'&&row.weekdays.includes(isoWeekday(day)),snapshot:row};
}
export function latestHabitLog(logs,habitId,day){
 return logs.filter(x=>x.habit_id===habitId&&x.day===day).sort((a,b)=>b.revision-a.revision)[0]||null;
}
export function habitCalendar(habit,revisions,logs,end,days=30){
 return Array.from({length:days},(_,i)=>{
   const day=addDaysToDateKey(end,i-days+1),entry=latestHabitLog(logs,habit.id,day),definition=habitOnDay(habit,revisions,day);
   return {day,entry,definition,scheduled:entry?entry.scheduled:definition?.scheduled??false,state:entry?.outcome??(definition?.scheduled?'unknown':'not_scheduled')};
 });
}
export function habitStats(calendar){
 const planned=calendar.filter(x=>x.scheduled);
 const counts={planned:planned.length,done:0,partial:0,missed:0,exception:0,unknown:0};
 for(const day of planned)if(Object.hasOwn(counts,day.state))counts[day.state]++;
 const eligible=counts.planned-counts.exception;
 const observed=counts.done+counts.partial+counts.missed;
 let streak=0,uncertain=false;
 for(const day of [...calendar].reverse()){
  if(!day.scheduled||day.state==='exception')continue;
  if(day.state==='done'){streak++;continue;}
  if(day.state==='unknown')uncertain=true;
  break;
 }
 return {...counts,observed,rate:eligible?counts.done/eligible:null,coverage:eligible?observed/eligible:null,streak,uncertain};
}
export function habitToday(habit,now=new Date()){return dateKeyInTimeZone(now,habit.time_zone);}

export function habitPattern(calendar){
 // Exclude current day and unrecorded/exception days: missing evidence is not failure.
 const observed=calendar.slice(0,-1).filter(x=>x.scheduled&&['done','partial','missed'].includes(x.state));
 if(observed.length<6)return null;
 const difficult=observed.filter(x=>x.state==='missed'||x.state==='partial'||Number(x.entry?.difficulty)>=4);
 const recent=observed.slice(-6);
 if(difficult.length<3||recent.filter(x=>difficult.includes(x)).length<3||difficult.length/observed.length<0.4)return null;
 return {observed:observed.length,difficult:difficult.length,message:'Hay varias realizaciones parciales, dificultades o incumplimientos registrados. ¿Hay un horario, una frecuencia o un obstáculo que quieras revisar?'};
}
