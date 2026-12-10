import {useEffect,useMemo,useRef,useState} from 'react';
import './planner-focus-mode.css';
import {PlannerVoiceInput} from './PlannerVoiceInput.jsx';
import {PlannerSummaryPanel} from './PlannerSummaryPanel.jsx';
import {loadPlannerSettings,saveCapacityPreference,clearCapacityPreference} from '../services/planner-settings.js';
import {supabase} from '../../../lib/supabase.js';
import {formatInstantInTimeZone} from '../../agenda/domain/temporal.js';
import {dateKeyInTimeZone} from '../../../lib/date-time.js';
import {buildProgressGraph} from '../../progress/domain/progress-graph.js';
import {usePrivatePagedRows} from '../../../shared/hooks/usePrivatePagedRows.js';
import {proposeFocus} from '../domain/planner.js';
import {preparePlannerAgenda,isActiveSeries} from '../domain/planner-availability.js';
import {agendaDayEvidence,summarizeDay,suggestNextSlot} from '../domain/planner-day.js';
import {loadDailyPlan,dailyPlanIntent,appendDailyPlan} from '../services/daily-plan.js';
import {interpretDayChange,suggestCapacityPattern} from '../domain/planner-context.js';
import {transcribeLocalVoiceFile} from '../../inbox/domain/local-voice-transcription.js';
import {executionIntent,executeTaskTransition} from '../services/planner-execution.js';

const decisionLabel={accepted:'Aceptado',rejected:'Rechazado',rest:'Descanso',closed:'Cerrado'};
const liveTask=t=>t&&!t.archived_at&&!t.deleted_at&&['todo','in_progress'].includes(t.status);

export function PlannerFocus({tasks,goals,subgoals,projects=[],taskProjectLinks=[],areas=[],contributionRelations,today,profile,refreshKey,runAction,busy,openAgenda,openProgress,dataReady=true,dataError=''}){
 const [capacity,setCapacity]=useState(null);
 const [draft,setDraft]=useState('');
 const [excludedIds,setExcludedIds]=useState([]);
 const [zone,setZone]=useState(null);
 const [plan,setPlan]=useState(null);
 const [planState,setPlanState]=useState('loading');
 const [agenda,setAgenda]=useState(null);
 const [agendaError,setAgendaError]=useState('');
 const [online,setOnline]=useState(()=>globalThis.navigator?.onLine!==false);
 const [now,setNow]=useState(()=>Date.now());
 const [executionId,setExecutionId]=useState(null);
 const [cancelIntent,setCancelIntent]=useState(false);
 const [manualFocus,setManualFocus]=useState('');
 const [retry,setRetry]=useState(0);
 const [windowDraft,setWindowDraft]=useState('');
 const [slotError,setSlotError]=useState('');
 const [checkingSlot,setCheckingSlot]=useState(false);
 const [changeText,setChangeText]=useState('');
 const [interpretation,setInterpretation]=useState(null);
 const [transcribing,setTranscribing]=useState(false);
 const [voiceStatus,setVoiceStatus]=useState('');
 const [pattern,setPattern]=useState(null);
 const [journal,setJournal]=useState([]);
 const [journalReady,setJournalReady]=useState(false);
 const [outcomeNote,setOutcomeNote]=useState('');
 const [pendingExecution,setPendingExecution]=useState(null);
 const [settings,setSettings]=useState(null);
 const [concentrated,setConcentrated]=useState(false);
 const [preferredAreaId,setPreferredAreaId]=useState('');
 const [verifiedAgenda,setVerifiedAgenda]=useState(null);
 const [verifyingAgenda,setVerifyingAgenda]=useState(false);
 const [undoChange,setUndoChange]=useState(null);
 const [restOverride,setRestOverride]=useState(false);
 const restoredDay=useRef(null);
 const day=zone?dateKeyInTimeZone(new Date(now),zone):today;
 useEffect(()=>{
   const change=()=>setOnline(globalThis.navigator?.onLine!==false);
   window.addEventListener('online',change);window.addEventListener('offline',change);
   const timer=setInterval(()=>setNow(Date.now()),30000);
   return()=>{window.removeEventListener('online',change);window.removeEventListener('offline',change);clearInterval(timer);};
 },[]);
 useEffect(()=>{
   let alive=true;setZone(null);setPlanState('loading');
   if(!online||!profile?.id) return;
   (async()=>{
     try{
       const pref=await supabase.from('user_preference').select('time_zone').eq('user_id',profile.id).maybeSingle();
       if(pref.error)throw pref.error;
       const value=pref.data?.time_zone||'America/Havana';
       dateKeyInTimeZone(new Date(),value);
       if(alive)setZone(value);
     }catch{if(alive)setPlanState('error');}
   })();
   return()=>{alive=false;};
 },[profile?.id,online,retry]);
 useEffect(()=>{
   let alive=true;setPlan(null);setPlanState('loading');
   if(!zone||!online)return;
   loadDailyPlan(supabase,profile.id,day).then(row=>{
      if(!alive)return;setPlan(row);setPlanState('ready');
      if(restoredDay.current!==day){restoredDay.current=day;setCapacity(row?.capacity_minutes??null);setDraft(row?.capacity_minutes==null?'':String(row.capacity_minutes));}
   }).catch(()=>{if(alive)setPlanState('error');});
   return()=>{alive=false;};
 },[profile?.id,zone,day,online,refreshKey,retry]);
 useEffect(()=>{
   let alive=true;setAgenda(null);setAgendaError('');
   if(!zone||!online)return;
   const tables=['calendar_event','calendar_event_occurrence','task_schedule','protected_time_block'];
   (async()=>{
     try{
       const results=await Promise.all(tables.map(table=>supabase.from(table).select('*').eq('owner_user_id',profile.id).limit(1000)));
       if(results.some(x=>x.error||!Array.isArray(x.data)))throw new Error('No se pudo consultar Agenda.');
       if(alive)setAgenda({events:results[0].data||[],occurrences:results[1].data||[],schedules:results[2].data||[],blocks:results[3].data||[],incomplete:results.some(x=>(x.data||[]).length>=1000)});
     }catch{if(alive)setAgendaError('Agenda no verificada.');}
   })();
   return()=>{alive=false;};
 },[profile?.id,zone,day,online,refreshKey,retry]);
 useEffect(()=>{setPreferredAreaId('');setRestOverride(false);setUndoChange(null);setCapacity(null);setDraft('');setManualFocus('');setExcludedIds([]);setExecutionId(null);setCancelIntent(false);setWindowDraft('');setSlotError('');setChangeText('');setInterpretation(null);},[day]);
 useEffect(()=>{
   let alive=true;setPattern(null);
   if(!online||!zone)return;
   (async()=>{
     try{
       const {data,error}=await supabase.from('daily_plan_decision').select('plan_date,revision,decision,capacity_minutes').eq('owner_user_id',profile.id).lt('plan_date',day).order('plan_date',{ascending:false}).order('revision',{ascending:false}).limit(200);
       if(!error&&Array.isArray(data)&&alive)setPattern(suggestCapacityPattern(data));
     }catch{/* no history hypothesis on missing data */}
   })();
   return()=>{alive=false;};
 },[profile?.id,zone,day,online,refreshKey]);
 useEffect(()=>{
   let alive=true;setJournal([]);setJournalReady(false);
   if(!zone||!online)return;
   (async()=>{
     try{
       const {data,error}=await supabase.from('planner_execution_event').select('id,task_id,action,note,occurred_at').eq('owner_user_id',profile.id).gte('occurred_at',new Date(now-48*3600000).toISOString()).order('occurred_at',{ascending:false}).limit(1000);
       if(!error&&Array.isArray(data)&&data.length<1000&&alive){setJournal(data);setJournalReady(true);}
     }catch{/* report no verified journal */}
   })();
   return()=>{alive=false;};
 },[profile?.id,zone,day,online,refreshKey]);
 useEffect(()=>{
   let alive=true;setSettings(null);
   if(!online||!profile?.id)return;
   loadPlannerSettings(supabase,profile.id).then(value=>{if(alive)setSettings(value);}).catch(()=>{});
   return()=>{alive=false;};
 },[profile.id,online,refreshKey]);
 const excluded=useMemo(()=>[...excludedIds,...(plan?.decision==='rejected'&&plan.focus_task_id?[plan.focus_task_id]:[])],[excludedIds,plan]);
 const activeAgenda=verifiedAgenda?.base===agenda&&verifiedAgenda.day===day?verifiedAgenda.value:agenda;
 const evidence=useMemo(()=>activeAgenda&&zone?agendaDayEvidence({...activeAgenda,day,zone,now}):null,[activeAgenda,day,zone,now]);
 const progressNodes=usePrivatePagedRows('progress_node_detail',profile,refreshKey);
 const progressEdges=usePrivatePagedRows('progress_dependency',profile,refreshKey);
 const progressRequirements=usePrivatePagedRows('progress_requirement_state',profile,refreshKey);
 const progressConditions=usePrivatePagedRows('progress_condition',profile,refreshKey);
 const progressReady=[progressNodes,progressEdges,progressRequirements,progressConditions].every(x=>!x.loading&&!x.localError)&&online;
 const dependencyStates=useMemo(()=>{if(!progressReady)return null;const graph=buildProgressGraph(progressNodes.rows,progressEdges.rows,progressRequirements.rows);return Object.fromEntries(tasks.map(t=>[t.id,graph.state(t.id)]));},[tasks,progressReady,progressNodes.rows,progressEdges.rows,progressRequirements.rows]);
 const dependencyBlocked=task=>!dependencyStates||['blocked','review','unavailable'].includes(dependencyStates[task.id]?.status);
 const context={dependencyStates,projects,taskProjectLinks,schedules:activeAgenda?.schedules||[],now,preferredAreaId:preferredAreaId||null,agendaEvidence:evidence,declaredContext:capacity===null?null:'Capacidad declarada: '+capacity+' min.'};
 const proposal=useMemo(()=>{
   const base=proposeFocus({...context,tasks,goals,subgoals,contributionRelations,today:day,capacityMinutes:capacity,excludedIds:excluded.filter(id=>id!==manualFocus)});
   if(!manualFocus)return base;
   const task=tasks.find(t=>t.id===manualFocus&&liveTask(t));
   if(!task)return base;
   const first=proposeFocus({...context,tasks:[task],goals,subgoals,contributionRelations,today:day,capacityMinutes:capacity});
   if(!first.focus)return base;
   const rest=proposeFocus({...context,tasks,goals,subgoals,contributionRelations,today:day,capacityMinutes:first.remainingMinutes,excludedIds:[...excluded,manualFocus]});
   const next=[rest.focus,...rest.next].filter(Boolean).slice(0,2);
   return {...base,focus:first.focus,next,remainingMinutes:capacity===null?null:first.remainingMinutes-next.reduce((n,x)=>n+x.minutes,0)};
 },[tasks,goals,subgoals,contributionRelations,day,capacity,excluded,manualFocus,projects,taskProjectLinks,activeAgenda,evidence,now,preferredAreaId,dependencyStates]);
 const slot=useMemo(()=>activeAgenda&&zone&&windowDraft&&proposal.focus?suggestNextSlot({...activeAgenda,day,zone,now,windowMinutes:Number(windowDraft),durationMinutes:proposal.focus.minutes}):null,[activeAgenda,zone,day,now,windowDraft,proposal.focus]);
 const summary=useMemo(()=>summarizeDay(tasks,day,zone||'America/Havana'),[tasks,day,zone]);
 const execution=tasks.find(t=>t.id===executionId&&liveTask(t))||tasks.find(t=>t.status==='in_progress'&&liveTask(t));
 const todayJournal=journal.filter(row=>dateKeyInTimeZone(new Date(row.occurred_at),zone||'America/Havana')===day);
 const validDraft=draft===''||(/^\d+$/.test(draft)&&Number(draft)<=1440);
 const canSave=dataReady&&online&&planState==='ready'&&!busy;
 const acceptedIds=[plan?.focus_task_id,plan?.next_task_id,plan?.later_task_id].filter(Boolean);
 const save=async(decision)=>{
   if(!canSave||(decision==='accepted'&&!progressReady))return;
   const selected=['rest','closed'].includes(decision)?[]:[proposal.focus,...proposal.next].filter(Boolean).map(x=>x.task.id);
   const intent=dailyPlanIntent({ownerId:profile.id,day,previous:plan,decision,taskIds:selected,capacity});
   const ok=await runAction(async()=>{const row=await appendDailyPlan(supabase,intent);setPlan(row);},'Decisión del día guardada.');
   if(!ok)setPlanState('error');
   if(ok&&decision==='rejected'){setManualFocus('');setExcludedIds(ids=>[...ids,...selected.slice(0,1)]);}
 };
 const transition=async(task,action)=>{
   if(!dataReady||!online||busy||!task?.updated_at||(action==='start'&&dependencyBlocked(task)))return;
   const note=['partial','block','cancel','complete'].includes(action)?outcomeNote.trim():null;
   const previous=pendingExecution;
   const intent=previous&&previous.p_task_id===task.id&&previous.p_expected_updated_at===task.updated_at&&previous.p_action===action&&previous.p_note===(note||null)?previous:executionIntent(task,profile.id,action,note);
   setPendingExecution(intent);
   const ok=await runAction(()=>executeTaskTransition(supabase,task,profile.id,action,note,intent),'Estado de tarea actualizado.');
   if(ok){setPendingExecution(null);setOutcomeNote('');setExecutionId(action==='start'?task.id:null);setConcentrated(action==='start');setCancelIntent(false);}
 };
 const applyContext=(value)=>{
   if(!['capacity','rest'].includes(value?.kind))return;
   setUndoChange({capacity,draft,excludedIds,manualFocus});
   setCapacity(value.minutes);setDraft(String(value.minutes));setExcludedIds([]);setManualFocus('');
 };
 const interpret=()=>{
   const value=interpretDayChange(changeText);setInterpretation(value);
   if(settings?.auto_replan===true&&value.kind==='capacity')applyContext(value);
 };
 const applyInterpretation=()=>applyContext(interpretation);
 const revertContext=()=>{if(undoChange){setCapacity(undoChange.capacity);setDraft(undoChange.draft);setExcludedIds(undoChange.excludedIds);setManualFocus(undoChange.manualFocus);setUndoChange(null);}};
 const transcribe=async(file)=>{
   if(!file||transcribing)return;
   setTranscribing(true);setVoiceStatus('Preparando audio local…');
   try{
     const result=await transcribeLocalVoiceFile(file,{onStatus:setVoiceStatus});
     if(!result.text.trim())throw new Error('No se reconoció texto.');
     setChangeText(result.text.slice(0,2000));setInterpretation(null);setVoiceStatus('Texto reconocido. Revísalo antes de interpretarlo.');
   }catch(error){setVoiceStatus(error?.message||'No se pudo transcribir el audio localmente.');}
   finally{setTranscribing(false);}
 };
 const verifyAgenda=async()=>{
   if(!agenda||!zone||!online||verifyingAgenda)return;
   setVerifyingAgenda(true);setSlotError('');
   const original=agenda,requestedDay=day;
   try{
     let snapshot=original;
     const activeSeries=snapshot.events.filter(isActiveSeries);
     if(activeSeries.length>50)throw new Error('Demasiadas series para certificar una franja; revisa Agenda.');
     if(activeSeries.length){
       for(let i=0;i<activeSeries.length;i+=5){
         const result=await supabase.functions.invoke('agenda-event-series-materialize',{body:{seriesIds:activeSeries.slice(i,i+5).map(x=>x.id)}});
         if(result.error)throw new Error('No se pudo verificar la materialización recurrente; revisa Agenda.');
       }
       const result=await supabase.from('calendar_event_occurrence').select('*').eq('owner_user_id',profile.id).limit(1000);
       if(result.error||!Array.isArray(result.data))throw new Error('Ocurrencias no verificadas.');
       snapshot={...snapshot,occurrences:result.data,incomplete:snapshot.incomplete||result.data.length>=1000};
     }
     const value=await preparePlannerAgenda({...snapshot,day,zone,now:Date.now()},async ranges=>{
       const {data,error}=await supabase.functions.invoke('agenda-time-resolve',{body:{ranges}});
       if(error)throw error;return data;
     });
     setVerifiedAgenda({base:original,day:requestedDay,value});
     if(agendaDayEvidence({...value,day,zone,now:Date.now()}).unresolved)setSlotError('Hay recurrencias o bloques que no se pudieron certificar. No se propone una franja insegura.');
   }catch(error){setSlotError(error.message||'Agenda no verificada.');}
   finally{setVerifyingAgenda(false);}
 };
 const verifySlot=async()=>{
   if(!slot||!online||checkingSlot||!proposal.focus||!zone)return;
   setCheckingSlot(true);setSlotError('');
   try{
     const start=formatInstantInTimeZone(slot.startsAt,zone).slice(0,16);
     const end=formatInstantInTimeZone(slot.endsAt,zone).slice(0,16);
     const response=await supabase.functions.invoke('agenda-time-resolve',{body:{timeZone:zone,start:{localDateTime:start,disambiguation:'earlier',gapStrategy:'reject'},end:{localDateTime:end,disambiguation:'earlier',gapStrategy:'reject'}}});
     if(response.error||response.data?.authoritative!==true||Date.parse(response.data.startsAt)!==Date.parse(slot.startsAt)||Date.parse(response.data.endsAt)!==Date.parse(slot.endsAt))throw new Error('No se pudo confirmar la equivalencia horaria; revisa Agenda.');
     openAgenda({ownerId:profile.id,taskId:proposal.focus.task.id,timeZone:zone,startsAt:slot.startsAt,endsAt:slot.endsAt});
   }catch(error){setSlotError(error.message||'No se pudo verificar la franja.');}finally{setCheckingSlot(false);}
 };
 const start=task=>{if(task&&plan?.decision==='accepted'&&acceptedIds.includes(task.id))transition(task,'start');};
 if(!dataReady)return <section className="today-insight-card" aria-label="Propuesta de enfoque"><p role="status">{dataError||'Actualizando los datos del planificador…'}</p></section>;
 return <section className={'today-insight-card'+(concentrated&&execution?' today-planner-focus-mode':'')} aria-label="Propuesta de enfoque" style={{marginBottom:'1rem'}}>
   <div className="today-insight-heading"><div><span className="insight-kicker">PLANIFICADOR · PROPUESTA</span><h2>Una prioridad, dos siguientes</h2></div></div>
   <p className="muted">Lista orientativa; no reserva tiempo ni modifica compromisos de Agenda.</p>
   {!progressReady&&<p role="status">Dependencias sin verificar. No se puede aceptar ni iniciar una nueva prioridad.</p>}
   {progressReady&&tasks.filter(t=>liveTask(t)&&dependencyBlocked(t)).length>0&&<div><p>Acciones con requisitos pendientes o por revisar:</p><ul>{tasks.filter(t=>liveTask(t)&&dependencyBlocked(t)).map(t=><li key={t.id}>{t.action} — {[...(dependencyStates[t.id]?.blocked||[]),...(dependencyStates[t.id]?.review||[])].map(r=>r.node?.title||progressConditions.rows.find(c=>c.id===r.edge.id)?.title||'Requisito no disponible').join(', ')||'Estado no verificado'}</li>)}</ul><button type="button" className="text-button" onClick={()=>openProgress?.()}>Revisar mapa de progreso</button></div>}
   {planState==='loading'&&<p className="muted">Consultando decisiones guardadas…</p>}
   {planState==='error'&&<div><p className="form-error">No se pudo verificar el plan guardado. Las decisiones persistentes están desactivadas.</p><button type="button" className="text-button" disabled={!online||busy} onClick={()=>setRetry(n=>n+1)}>Volver a consultar el plan</button></div>}
   {!online&&<p className="muted">Sin conexión: las decisiones no se guardan.</p>}
   {plan&&<p><strong>Última decisión: {decisionLabel[plan.decision]} · revisión {plan.revision}</strong>{plan.decision==='accepted'&&acceptedIds.length>0&&<span> · {acceptedIds.map(id=>tasks.find(t=>t.id===id)?.action||'Tarea ya no disponible').join(' / ')}</span>}</p>}
   {evidence?<p>Agenda hoy: {evidence.commitments} compromisos · {evidence.reservations} reservas · {evidence.protectedBlocks} bloques protegidos. {evidence.occupied?'Hay tiempo ocupado ahora. ':''}{evidence.unresolved?'Existen recurrencias o datos incompletos; disponibilidad sin certificar.':''}</p>:<p className="muted">{agendaError||'Consultando Agenda…'}</p>}
   <button type="button" className="text-button" onClick={()=>openAgenda()}>Revisar y reservar en Agenda →</button>
   {execution?<section aria-label="Modo de ejecución"><button type="button" className="text-button" onClick={()=>setConcentrated(x=>!x)}>{concentrated?'Volver a la vista completa':'Modo concentrado'}</button>
     <h3>En ejecución: {execution.action}</h3>
     <p>{execution.description||'Resultado esperado: realizar la acción indicada.'}</p>
     {execution.status==='in_progress'&&<>
       <label>Resultado o impedimento (opcional) <textarea rows={2} maxLength={1000} value={outcomeNote} onChange={event=>setOutcomeNote(event.target.value)}/></label>
       <button type="button" className="button" disabled={!online||busy} onClick={()=>transition(execution,'pause')}>Pausar ejecución</button>
       <button type="button" className="button" disabled={!online||busy} onClick={()=>transition(execution,'complete')}>Registrar resultado completo</button>
       <button type="button" className="text-button" disabled={!online||busy} onClick={()=>transition(execution,'partial')}>Avancé, pero no terminé</button>
       <button type="button" className="text-button" disabled={!online||busy} onClick={()=>transition(execution,'block')}>Registrar impedimento</button>
       <button type="button" className="text-button" disabled={!online||busy} onClick={()=>setCancelIntent(true)}>Ya no corresponde</button>
       {cancelIntent&&<div><p>Cancelar la tarea no cancela sus reservas. Revisa Agenda si corresponde.</p><button type="button" disabled={!online||busy} onClick={()=>transition(execution,'cancel')}>Confirmar cancelación de tarea</button><button type="button" onClick={()=>setCancelIntent(false)}>Conservar tarea</button></div>}
     </>}
   </section>:null}
   <div hidden={Boolean(concentrated&&execution)}>
   {plan?.decision==='rest'&&!restOverride?<><p>Descanso registrado. No se propondrán nuevas acciones hasta que decidas retomar.</p><button type="button" className="button" onClick={()=>setRestOverride(true)}>Retomar planificación</button></>:proposal.focus?<><p><strong>Prioridad propuesta: {proposal.focus.task.action}</strong></p><p>{proposal.focus.reason.join(' · ')}</p><details><summary>Los seis criterios de esta recomendación</summary><dl>{Object.entries(proposal.focus.criteria||{}).map(([key,value])=><div key={key}><dt>{key}</dt><dd>{value}</dd></div>)}</dl></details>
     {proposal.next.length>0&&<ol aria-label="Siguientes propuestas">{proposal.next.map((item,i)=><li key={item.task.id}>{'Siguiente '+(i+1)+': '+item.task.action+' — '+item.reason.join(' · ')}</li>)}</ol>}
     <button type="button" className="button" disabled={!canSave||!progressReady} onClick={()=>save('accepted')}>Guardar plan propuesto</button>
     {!execution&&proposal.focus.task.status==='todo'&&!(plan?.decision==='accepted'&&acceptedIds.includes(proposal.focus.task.id))&&<button type="button" className="button" disabled={!online||busy||!proposal.focus.task.updated_at||dependencyBlocked(proposal.focus.task)} onClick={()=>transition(proposal.focus.task,'start')}>Empezar esta prioridad sin aceptar el plan completo</button>}
     <button type="button" className="text-button" disabled={!canSave} onClick={()=>save('rejected')}>Rechazar propuesta</button>
     <button type="button" className="text-button" onClick={()=>{setManualFocus('');setExcludedIds(ids=>[...ids,proposal.focus.task.id]);}}>Proponer otra acción</button>
     {!execution&&plan?.decision==='accepted'&&acceptedIds.map(id=>tasks.find(t=>t.id===id)).filter(t=>liveTask(t)&&t.status==='todo').map((task,i)=><button type="button" className="button" key={task.id} disabled={!canSave||!task.updated_at||dependencyBlocked(task)} onClick={()=>start(task)}>{i===0?'Iniciar tarea del plan: ':'Elegir tarea del plan: '}{task.action}</button>)}
   </>:<p>No hay una tarea elegible con el contexto indicado.</p>}
   <details><summary>Editar propuesta / Mi día cambió</summary>
     <label>Cuéntame qué cambió <textarea rows={3} maxLength={2000} value={changeText} onChange={event=>{setChangeText(event.target.value);setInterpretation(null);}} placeholder="Por ejemplo: Me quedan 45 minutos"/></label>
     <button type="button" className="button" disabled={!changeText.trim()} onClick={interpret}>Interpretar cambio</button>
     <PlannerVoiceInput onFile={transcribe} disabled={transcribing||busy}/>
     <label>O selecciona/graba un audio para transcribir aquí <input type="file" accept="audio/*" capture="user" disabled={transcribing||busy} onChange={event=>{const file=event.target.files?.[0];event.target.value='';void transcribe(file);}}/></label>
     <small>Whisper procesa el audio en este dispositivo. No se sube el audio ni se guarda automáticamente el texto.</small>
     {voiceStatus&&<p role="status">{voiceStatus}</p>}
     {interpretation&&<div role="status"><strong>{interpretation.kind==='authorization'?'Necesita autorización':interpretation.kind==='clarify'?'Necesita aclaración':'Propuesta interpretada'}</strong><p>{interpretation.message}</p>{['capacity','rest'].includes(interpretation.kind)&&<button type="button" className="button" onClick={applyInterpretation}>Aplicar a la propuesta</button>}{interpretation.kind==='authorization'&&<button type="button" className="text-button" onClick={()=>openAgenda()}>Revisar compromiso</button>}</div>}
     {undoChange&&<div><p>Se reorganizaron únicamente las sugerencias flexibles. Ninguna reserva o tarea fue modificada.</p><button type="button" className="text-button" onClick={revertContext}>Deshacer reorganización</button></div>}
     {settings?.preferred_capacity_minutes!=null&&<div><p>Preferencia confirmada: {settings.preferred_capacity_minutes} minutos. No equivale a disponibilidad real de hoy.</p><button type="button" className="text-button" onClick={()=>{setCapacity(settings.preferred_capacity_minutes);setDraft(String(settings.preferred_capacity_minutes));}}>Aplicar preferencia hoy</button><button type="button" className="text-button" disabled={busy||!online} onClick={()=>runAction(()=>clearCapacityPreference(supabase,profile.id),'Preferencia restablecida.')}>Restablecer preferencia</button></div>}
     {pattern&&settings?.dismissed_capacity_minutes!==pattern.minutes&&settings?.preferred_capacity_minutes!==pattern.minutes&&<div><p>{pattern.message} · {pattern.minutes} min.</p><button type="button" className="text-button" onClick={()=>{setCapacity(pattern.minutes);setDraft(String(pattern.minutes));}}>Usar esta estimación hoy</button><button type="button" className="text-button" disabled={busy||!online||!settings} onClick={()=>runAction(()=>saveCapacityPreference(supabase,profile.id,pattern.minutes,true),'Preferencia confirmada.')}>Confirmar como preferencia</button><button type="button" className="text-button" disabled={busy||!online||!settings} onClick={()=>runAction(()=>saveCapacityPreference(supabase,profile.id,pattern.minutes,false),'Hipótesis descartada.')}>Descartar hipótesis</button></div>}
     <form onSubmit={event=>{event.preventDefault();if(validDraft){setCapacity(draft===''?null:Number(draft));setExcludedIds([]);}}}>
       <label>Minutos que puedes dedicar (opcional) <input type="number" min="0" max="1440" step="1" value={draft} onChange={event=>setDraft(event.target.value)}/></label>
       <button type="submit" className="button" disabled={!validDraft}>Recalcular propuesta</button>
     </form>
     <label>Área que quieres atender (opcional) <select value={preferredAreaId} onChange={event=>setPreferredAreaId(event.target.value)}><option value="">Sin preferencia de área</option>{areas.filter(a=>!a.archived_at&&!a.deleted_at&&a.status==='active').map(a=><option key={a.id} value={a.id}>{a.title}</option>)}</select></label>
     <label>Elegir otra prioridad <select value={manualFocus} onChange={event=>setManualFocus(event.target.value)}><option value="">Recomendación inicial</option>{tasks.filter(t=>liveTask(t)&&!dependencyBlocked(t)).map(t=><option key={t.id} value={t.id}>{'Elegir: '+t.action}</option>)}</select></label>
     <p className="muted">Las tareas sin duración quedan fuera cuando indicas tiempo disponible. No se modifica ninguna tarea.</p>
     {capacity!==null&&<p>Tiempo declarado: {capacity} min · sin asignar: {proposal.remainingMinutes} min</p>}
     <button type="button" className="text-button" onClick={()=>{setCapacity(null);setDraft('');setExcludedIds([]);setManualFocus('');}}>Restablecer propuesta</button>
   </details>
   <details><summary>Buscar franja para la prioridad</summary>
     <button type="button" className="button" disabled={!online||!agenda||verifyingAgenda||busy} onClick={verifyAgenda}>{verifyingAgenda?'Comprobando Agenda…':'Comprobar recurrencias y bloques protegidos'}</button>
     <label>Disponibilidad continua desde ahora (minutos) <input type="number" min="1" max="1440" step="1" value={windowDraft} onChange={event=>{setWindowDraft(event.target.value);setSlotError('');}}/></label>
     {slot?<><p>Franja candidata: {formatInstantInTimeZone(slot.startsAt,zone).slice(11,16)} – {formatInstantInTimeZone(slot.endsAt,zone).slice(11,16)} ({zone}). No se ha creado una reserva.</p><button type="button" className="button" disabled={!online||busy||checkingSlot} onClick={verifySlot}>{checkingSlot?'Verificando horario…':'Revisar franja en Agenda'}</button></>:<p className="muted">No hay una franja verificable con los datos actuales. Si hay recurrencias o bloques semanales, comprueba primero su disponibilidad.</p>}
     {slotError&&<p className="form-error">{slotError}</p>}
   </details>
   <details><summary>Resumen del día</summary><p>Completadas hoy: {summary.completed}. Estado actual: {summary.partialOpen} con avance parcial, {summary.blocked} bloqueadas, {summary.pending} pendientes.</p><p className="muted">Las cifras de pendientes son el estado actual. Cerrar no cancela tareas ni bloquea la aplicación.</p>{journalReady?<><p>Resultados registrados en el planificador hoy: {todayJournal.filter(x=>x.action==='complete').length} completos, {todayJournal.filter(x=>x.action==='partial').length} parciales, {todayJournal.filter(x=>x.action==='block').length} bloqueos.</p><ul>{todayJournal.filter(x=>!['start','pause'].includes(x.action)).slice(0,10).map(x=><li key={x.id}>{tasks.find(t=>t.id===x.task_id)?.action||'Tarea'} · {x.action}{x.note?' · '+x.note:''}</li>)}</ul></>:<p className="muted">Historial de ejecución no verificado.</p>}<button type="button" className="button" disabled={!canSave} onClick={()=>save('closed')}>Terminé por hoy</button><PlannerSummaryPanel profile={profile} refreshKey={refreshKey} busy={busy} runAction={runAction} settings={settings} onSettings={setSettings}/></details>
   <button type="button" className="text-button" disabled={!canSave} onClick={()=>save('rest')}>Registrar descanso</button>
   <details><summary>Cómo se ha calculado</summary><ul>{proposal.limitations.map(text=><li key={text}>{text}</li>)}</ul></details>
   </div>
 </section>;
}
