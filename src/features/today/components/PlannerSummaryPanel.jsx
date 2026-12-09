import {useEffect,useState} from 'react';
import {supabase} from '../../../lib/supabase.js';
import {loadPlannerSettings,savePlannerSettings,loadPlannerSummaries} from '../services/planner-settings.js';
export function PlannerSummaryPanel({profile,refreshKey,busy,runAction,settings,onSettings}){
 const [summaries,setSummaries]=useState([]);
 const [closeTime,setCloseTime]=useState('');
 const [autoReplan,setAutoReplan]=useState(false);
 const [ready,setReady]=useState(false);
 const [error,setError]=useState('');
 const [selectedDate,setSelectedDate]=useState('');
 const [reload,setReload]=useState(0);
 useEffect(()=>{
   let alive=true;setReady(false);setError('');
   if(profile.offlineOnly||globalThis.navigator?.onLine===false)return;
   Promise.all([loadPlannerSettings(supabase,profile.id),loadPlannerSummaries(supabase,profile.id)]).then(([pref,rows])=>{
     if(!alive)return;
     setCloseTime(pref.close_time?.slice(0,5)||'');setAutoReplan(pref.auto_replan===true);onSettings?.(pref);setSummaries(rows);setSelectedDate(current=>rows.some(row=>row.plan_date===current)?current:rows[0]?.plan_date||'');setReady(true);
   }).catch(()=>{if(alive)setError('No se pudo consultar la configuración o el historial de resúmenes.');});
   return()=>{alive=false;};
 },[profile.id,profile.offlineOnly,refreshKey,reload]);
 const selected=summaries.find(row=>row.plan_date===selectedDate);
 const save=async(event)=>{
   event.preventDefault();if(!ready||busy)return;
   const ok=await runAction(()=>savePlannerSettings(supabase,profile.id,{closeTime:closeTime||null,autoReplan}),'Preferencias del planificador guardadas.');
   if(ok)onSettings?.({...settings,owner_user_id:profile.id,close_time:closeTime||null,auto_replan:autoReplan});
 };
 return <div className="planner-summary-settings">
   {error&&<p className="form-error">{error}</p>}
   <button type="button" className="text-button" onClick={()=>setReload(n=>n+1)}>Actualizar historial diario</button>
   {summaries.length>0&&<><label>Resumen guardado <select value={selectedDate} onChange={e=>setSelectedDate(e.target.value)}>{summaries.map(row=><option key={row.plan_date} value={row.plan_date}>{row.plan_date}</option>)}</select></label>
   {selected&&<article aria-label="Resumen diario guardado"><p><strong>{selected.plan_date} · {selected.manually_closed?'Cierre voluntario':'Preparación automática'}</strong></p><p>{selected.completed_tasks} tareas completadas · {selected.partial_results} avances parciales · {selected.blocked_results} impedimentos · {selected.cancelled_results} cancelaciones.</p><p>{selected.pending_tasks} tareas abiertas al registrar el resumen · {selected.finished_events} eventos u ocurrencias marcados finalizados.</p><small>Registro: {new Date(selected.prepared_at).toLocaleString('es',{timeZone:selected.time_zone})} ({selected.time_zone}). El resultado registrado no se interpreta como asistencia efectiva.</small></article>}</>}
   {ready&&!summaries.length&&<p className="muted">Aún no hay resúmenes guardados. El resumen automático se prepara en el servidor cuando configuras una hora.</p>}
   <form onSubmit={save}>
     <label>Hora aproximada del resumen automático <input type="time" value={closeTime} onChange={e=>setCloseTime(e.target.value)} disabled={!ready||busy}/></label>
     <p className="muted">Vacío: desactivado. Se utiliza tu zona horaria guardada, sin cerrar tareas ni impedir seguir trabajando.</p>
     <label><input type="checkbox" checked={autoReplan} onChange={e=>setAutoReplan(e.target.checked)} disabled={!ready||busy}/> Reorganizar automáticamente las sugerencias flexibles al interpretar cambios claros (sin cambiar tareas ni reservas)</label>
     <button type="submit" className="button" disabled={!ready||busy}>Guardar ajustes diarios</button>
   </form>
 </div>;
}
