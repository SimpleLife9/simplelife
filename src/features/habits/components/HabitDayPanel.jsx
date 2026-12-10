import {useState,useEffect} from 'react';
import {usePrivatePagedRows as useRows} from '../../../shared/hooks/usePrivatePagedRows.js';
import {habitToday,habitOnDay,latestHabitLog,outcomes} from '../domain/habits.js';
export function HabitDayPanel({profile,refreshKey,onOpen,agenda=false}){
 const h=useRows('habit',profile,refreshKey,q=>q.eq('owner_user_id',profile.id).order('name'));
 const r=useRows('habit_revision',profile,refreshKey,q=>q.eq('owner_user_id',profile.id));
 const l=useRows('habit_log',profile,refreshKey,q=>q.eq('owner_user_id',profile.id).order('day',{ascending:false}));
 const [now,setNow]=useState(()=>new Date());
 useEffect(()=>{const t=setInterval(()=>setNow(new Date()),30000);return()=>clearInterval(t);},[]);
 if(profile.offlineOnly)return null;
 const sources=[h,r,l],ready=sources.every(x=>!x.loading&&!x.localError);
 const rows=ready?h.rows.map(habit=>{const day=habitToday(habit,now),definition=habitOnDay(habit,r.rows,day),entry=latestHabitLog(l.rows,habit.id,day);return {habit,day,definition,entry};}).filter(x=>x.entry?.scheduled??x.definition?.scheduled).sort((a,b)=>(a.habit.preferred_time||'99:99').localeCompare(b.habit.preferred_time||'99:99')):[];
 return <section className="today-insight-card" aria-label={agenda?'Hábitos previstos en Agenda':'Hábitos de hoy'}><div className="today-insight-heading"><div><span className="insight-kicker">CONSTANCIA SIN PRESIÓN</span><h2>{agenda?'Hábitos previstos hoy':'Hábitos de hoy'}</h2></div><button type="button" className="text-button" onClick={()=>onOpen?.()}>Ver hábitos →</button></div>
 {agenda&&<p className="muted">Horarios preferidos, no reservas confirmadas. No ocupan ni liberan tiempo automáticamente.</p>}
 {!ready?<p className="muted">{sources.find(x=>x.localError)?.localError||'Consultando hábitos o historial incompleto.'}</p>:rows.length?rows.map(({habit,entry})=><article key={habit.id} className="today-progress-row"><div><strong>{habit.name}</strong><p>{habit.preferred_time?habit.preferred_time.slice(0,5)+' · '+habit.time_zone+' · ':''}{entry?outcomes[entry.outcome]:'Sin registrar'}</p></div><button type="button" className="text-button" onClick={()=>onOpen?.(habit.id)}>Abrir registro</button></article>):<p className="muted">No hay hábitos previstos hoy.</p>}
 </section>;
}
