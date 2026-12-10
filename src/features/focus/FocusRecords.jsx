import {useCallback,useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
import {uuidv7} from '../../lib/uuidv7.js';
import {formatDuration} from './timer.js';
const zone=()=>Intl.DateTimeFormat().resolvedOptions().timeZone||'UTC';
const modes={focus:'Deep Work',break:'Descanso',countdown:'Temporizador',stopwatch:'Cronómetro'};
export function FocusRecords({profile,history,onPreferences}){
 const [sessions,setSessions]=useState([]),[reminders,setReminders]=useState([]),[due,setDue]=useState([]);
 const [pref,setPref]=useState({focus_minutes:25,break_minutes:5,show_in_app:true});
 const [title,setTitle]=useState(''),[kind,setKind]=useState('reminder'),[start,setStart]=useState(''),[tz,setTz]=useState(zone),[repeat,setRepeat]=useState('once');
 const [error,setError]=useState(''),[notice,setNotice]=useState(''),[busy,setBusy]=useState(false),[loaded,setLoaded]=useState(false);
 const [rescheduling,setRescheduling]=useState(null);
 const alive=useRef(false), generation=useRef(0), inFlight=useRef(false);
 const load=useCallback(async()=>{
  const g=++generation.current;
  const results=await Promise.all([
   supabase.from('focus_session').select('id,mode,started_at,ended_at,elapsed_ms,outcome,task_id').eq('owner_user_id',profile.id).order('ended_at',{ascending:false}).limit(200),
   supabase.from('focus_reminder').select('id,title,kind,local_start,time_zone,recurrence,cancelled_at').eq('owner_user_id',profile.id).is('cancelled_at',null).order('local_start').limit(200),
   supabase.from('focus_due_occurrence').select('reminder_id,title,kind,occurrence_at').eq('owner_user_id',profile.id).is('acknowledged_at',null).order('occurrence_at',{ascending:false}).limit(100),
   supabase.from('focus_preference').select('focus_minutes,break_minutes,show_in_app').eq('owner_user_id',profile.id).maybeSingle()
  ]);
  if(!alive.current||g!==generation.current)return;
  const failed=results.find(r=>r.error);
  if(failed){setError(failed.error.message||'No se pudieron leer tus registros privados.');return;}
  setSessions(results[0].data||[]);setReminders(results[1].data||[]);setDue(results[2].data||[]);
  if(results[3].data){setPref(results[3].data);onPreferences?.(results[3].data);}
  setLoaded(true);
 },[profile.id,onPreferences]);
 useEffect(()=>{alive.current=true;load();return()=>{alive.current=false;generation.current++;};},[load]);
 useEffect(()=>{if(!loaded)return;const id=setInterval(async()=>{
  const {data,error}=await supabase.from('focus_due_occurrence').select('reminder_id,title,kind,occurrence_at').eq('owner_user_id',profile.id).is('acknowledged_at',null).order('occurrence_at',{ascending:false}).limit(100);
  if(alive.current&&!error)setDue(data||[]);
 },30000);return()=>clearInterval(id);},[profile.id,loaded]);
 const action=async(fn,message)=>{
  if(inFlight.current)return;
  inFlight.current=true;setBusy(true);setError('');setNotice('');
  try{await fn();if(alive.current){window.dispatchEvent(new Event('simplelife:focus-notices-changed'));setNotice(message);await load();}}
  catch(e){if(alive.current)setError(e.message||'No se confirmó la operación.');}
  finally{inFlight.current=false;if(alive.current)setBusy(false);}
 };
 const upload=()=>action(async()=>{
  const rows=history.map(r=>({id:r.id,owner_user_id:profile.id,mode:r.mode,started_at:new Date(r.startedAt).toISOString(),ended_at:new Date(r.endedAt).toISOString(),elapsed_ms:r.elapsedMs,outcome:r.outcome,task_id:r.taskId??null}));
  if(!rows.length)return;
  const {error}=await supabase.from('focus_session').upsert(rows,{onConflict:'id',ignoreDuplicates:true});if(error)throw error;
  const check=await supabase.from('focus_session').select('id,mode,started_at,ended_at,elapsed_ms,outcome,task_id').eq('owner_user_id',profile.id).in('id',rows.map(r=>r.id));
  if(check.error)throw check.error;
  if(!rows.every(r=>(check.data||[]).some(x=>x.id===r.id&&x.mode===r.mode&&Date.parse(x.started_at)===Date.parse(r.started_at)&&Date.parse(x.ended_at)===Date.parse(r.ended_at)&&Number(x.elapsed_ms)===r.elapsed_ms&&x.outcome===r.outcome&&(x.task_id??null)===r.task_id)))throw new Error('No se confirmaron todos los registros exactos.');
 },'Sesiones confirmadas en tu cuenta.');
 const create=e=>{e.preventDefault();if(!title.trim()||!start||!tz.trim())return;action(async()=>{
  const {error}=await supabase.from('focus_reminder').insert({id:uuidv7(),owner_user_id:profile.id,title:title.trim(),kind,local_start:start,time_zone:tz.trim(),recurrence:repeat});
  if(error)throw error;setTitle('');setStart('');
 },'Aviso guardado. Solo se muestra con la aplicación abierta.');};
 const acknowledge=r=>action(async()=>{
  const {error}=await supabase.from('focus_reminder_receipt').upsert({owner_user_id:profile.id,reminder_id:r.reminder_id,occurrence_at:r.occurrence_at},{onConflict:'reminder_id,occurrence_at',ignoreDuplicates:true});if(error)throw error;
  const check=await supabase.from('focus_reminder_receipt').select('reminder_id').eq('owner_user_id',profile.id).eq('reminder_id',r.reminder_id).eq('occurrence_at',r.occurrence_at).maybeSingle();
  if(check.error||!check.data)throw check.error||new Error('No se confirmó el aviso.');
 },'Aviso reconocido.');
 const cancel=r=>{if(!window.confirm('¿Cancelar este aviso y sus futuras repeticiones?'))return;action(async()=>{
  const {data,error}=await supabase.from('focus_reminder').update({cancelled_at:new Date().toISOString()}).eq('id',r.id).eq('owner_user_id',profile.id).select('id');
  if(error||data?.length!==1)throw error||new Error('No se confirmó la cancelación.');
 },'Aviso cancelado.');};
 const reschedule=(event,reminder)=>{
  event.preventDefault();
  const fields=new FormData(event.currentTarget);
  const replacementId=uuidv7();
  return action(async()=>{
   const {data,error}=await supabase.rpc('reschedule_focus_reminder',{
    p_reminder_id:reminder.id,p_replacement_id:replacementId,
    p_local_start:fields.get('start'),p_time_zone:fields.get('zone').trim(),
   });
   if(error||data!==replacementId)throw error||new Error('No se confirmó la reprogramación.');
   setRescheduling(null);
  },'Aviso reprogramado.');
 };
 const savePref=e=>{e.preventDefault();action(async()=>{
  const initial=await supabase.from('focus_preference').insert({owner_user_id:profile.id,...pref});
  if(initial.error&&initial.error.code!=='23505')throw initial.error;
  if(initial.error){const updated=await supabase.from('focus_preference').update(pref).eq('owner_user_id',profile.id).select('owner_user_id');if(updated.error||updated.data?.length!==1)throw updated.error||new Error('No se confirmó la preferencia.');}
 },'Preferencias guardadas.');};
 return <>
  <section className="content-card"><div className="section-title"><h2>Sesiones en tu cuenta</h2><span>Privado</span></div>
  <p className="muted">Envía explícitamente las sesiones finalizadas del dispositivo a tu cuenta. Reintentar no duplica registros.</p>
  <button type="button" className="button button-secondary" disabled={busy||!history.length} onClick={upload}>Guardar sesiones en mi cuenta</button>
  <ul className="space-rows">{sessions.map(r=><li key={r.id}><div><strong>{modes[r.mode]} · {formatDuration(Number(r.elapsed_ms))}</strong><small>{new Date(r.ended_at).toLocaleString()}</small></div><span>{r.outcome==='completed'?'Completada':'Interrumpida'}</span></li>)}</ul>
  </section>
  <section className="content-card"><div className="section-title"><h2>Alarmas y recordatorios</h2><span>Dentro de la aplicación</span></div>
  <p className="muted">No son alarmas críticas. La recurrencia sigue la zona indicada; se revisan hasta siete fechas locales recientes y los avisos únicos pendientes. No hay entrega con la app cerrada.</p>
  <form className="space-form" onSubmit={create}>
   <label>Título del aviso<input maxLength={160} required value={title} onChange={e=>setTitle(e.target.value)}/></label>
   <label>Tipo de aviso<select aria-label="Tipo de aviso" value={kind} onChange={e=>setKind(e.target.value)}><option value="reminder">Recordatorio</option><option value="alarm">Alarma</option></select></label>
   <label>Fecha y hora local<input required type="datetime-local" value={start} onChange={e=>setStart(e.target.value)}/></label>
   <label>Zona horaria IANA<input required maxLength={80} value={tz} onChange={e=>setTz(e.target.value)}/></label>
   <label>Repetición<select aria-label="Repetición" value={repeat} onChange={e=>setRepeat(e.target.value)}><option value="once">Una vez</option><option value="daily">Diaria</option><option value="weekly">Semanal</option></select></label>
   <button className="button button-primary" disabled={busy}>Guardar aviso</button>
  </form>
  {pref.show_in_app&&due.length>0&&<div role="status"><h3>Avisos pendientes ({due.length})</h3><ul className="space-rows">{due.map(r=><li key={r.reminder_id+':'+r.occurrence_at}><div><strong>{r.title}</strong><small>{new Date(r.occurrence_at).toLocaleString()}</small></div><button type="button" disabled={busy} onClick={()=>acknowledge(r)}>Reconocer aviso</button></li>)}</ul></div>}
  <ul className="space-rows">{reminders.map(r=><li key={r.id}>
   <div><strong>{r.title}</strong><small>{r.local_start.replace('T',' ')} · {r.time_zone} · {r.recurrence}</small></div>
   <button type="button" disabled={busy} onClick={()=>setRescheduling(r.id)}>Reprogramar aviso</button>
   <button type="button" disabled={busy} onClick={()=>cancel(r)}>Cancelar aviso</button>
   {rescheduling===r.id&&<form className="space-form" onSubmit={event=>reschedule(event,r)}>
    <label>Nueva fecha y hora<input type="datetime-local" name="start" required defaultValue={r.local_start.replace(' ','T').slice(0,16)}/></label>
    <label>Nueva zona horaria IANA<input name="zone" required maxLength={80} defaultValue={r.time_zone}/></label>
    <button disabled={busy}>Confirmar cambio</button><button type="button" onClick={()=>setRescheduling(null)}>Volver</button>
   </form>}
  </li>)}</ul>
  </section>
  <section className="content-card"><h2>Preferencias de concentración</h2><form className="space-form" onSubmit={savePref}>
   <label>Minutos de enfoque<input type="number" min="1" max="1440" required value={pref.focus_minutes} onChange={e=>setPref(p=>({...p,focus_minutes:Number(e.target.value)}))}/></label>
   <label>Minutos de descanso<input type="number" min="1" max="1440" required value={pref.break_minutes} onChange={e=>setPref(p=>({...p,break_minutes:Number(e.target.value)}))}/></label>
   <label><input type="checkbox" checked={pref.show_in_app} onChange={e=>setPref(p=>({...p,show_in_app:e.target.checked}))}/> Mostrar avisos dentro de la aplicación</label>
   <button className="button button-primary" disabled={busy||!loaded}>Guardar preferencias</button>
  </form>{notice&&<p role="status">{notice}</p>}{error&&<p role="alert">{error}</p>}</section>
 </>;
}
