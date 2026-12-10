import {useCallback,useEffect,useState} from 'react';
import {uuidv7} from '../../lib/uuidv7.js';
import {initialFocusState,focusStorageKey,decodeFocusState,focusTransition,settleFocus,remainingAt,formatDuration} from './timer.js';
import {FocusRecords} from './FocusRecords.jsx';
const labels={countdown:'Temporizador',stopwatch:'Cronómetro',focus:'Deep Work',break:'Descanso'};
const defaults={countdown:10,focus:25,break:5,stopwatch:0};
export function FocusPage({profile}){
 const key=focusStorageKey(profile.id);
 const [error,setError]=useState('');
 const [state,setState]=useState(()=>{
   try{return settleFocus(decodeFocusState(localStorage.getItem(key)),Date.now());}
   catch{return initialFocusState();}
 });
 const [now,setNow]=useState(()=>Date.now());
 const [mode,setMode]=useState('focus');
 const [minutes,setMinutes]=useState(defaults.focus);
 const [preferences,setPreferences]=useState(defaults);
 const onPreferences=useCallback(p=>setPreferences({countdown:10,stopwatch:0,focus:p.focus_minutes,break:p.break_minutes}),[]);
 useEffect(()=>{setMinutes(preferences[mode]);},[mode,preferences.focus,preferences.break]);
 useEffect(()=>{
   try {localStorage.setItem(key,JSON.stringify(state));}
   catch {setError('No se pudo guardar en este dispositivo. La sesión solo se conserva mientras esta pantalla esté abierta.');}
 },[key,state]);
 useEffect(()=>{
   const sync=()=>{const t=Date.now();setNow(t);setState(s=>settleFocus(s,t));};
   sync();const interval=setInterval(sync,250);
   document.addEventListener('visibilitychange',sync);
   return ()=>{clearInterval(interval);document.removeEventListener('visibilitychange',sync);};
 },[]);
 const dispatch=action=>{const t=Date.now();setNow(t);setState(s=>focusTransition(s,action,t));};
 const active=state.active;
 const last=state.history[0];
 const selectMode=next=>{setMode(next);setMinutes(preferences[next]);};
 const validMinutes=Number.isInteger(Number(minutes))&&Number(minutes)>=1&&Number(minutes)<=1440;
 const begin=()=>{if(active||mode!=='stopwatch'&&!validMinutes)return;dispatch({type:'start',mode,id:uuidv7(),durationMs:Number(minutes)*60000});};
 return <div className="spaces-page">
  <section className="content-card">
   <div className="section-title"><h2>Tiempo y concentración</h2><span>Privado en este dispositivo</span></div>
   <p className="muted">El tiempo se calcula por marcas horarias y se recupera al volver. No garantiza alarmas con la app cerrada, suspendida o el dispositivo apagado.</p>
   {!active?<form className="space-form" onSubmit={e=>{e.preventDefault();begin();}}>
    <label>Modo<select aria-label="Modo de tiempo" value={mode} onChange={e=>selectMode(e.target.value)}>{Object.entries(labels).map(([id,label])=><option key={id} value={id}>{label}</option>)}</select></label>
    {mode!=='stopwatch'&&<label>Minutos<input type="number" min="1" max="1440" step="1" required value={minutes} onChange={e=>setMinutes(e.target.value)}/></label>}
    <button className="button button-primary" disabled={mode!=='stopwatch'&&!validMinutes}>Iniciar sesión</button>
   </form>:<>
    <h3>{labels[active.mode]} · {active.status==='paused'?'En pausa':'En curso'}</h3>
    <p role="timer" aria-label="Tiempo de sesión" style={{fontSize:'clamp(2rem,8vw,4rem)',fontVariantNumeric:'tabular-nums',overflowWrap:'anywhere'}}>{formatDuration(remainingAt(active,now),active.mode!=='stopwatch')}</p>
    <div className="space-form">
     <button type="button" className="button button-secondary" onClick={()=>dispatch({type:active.status==='paused'?'resume':'pause'})}>{active.status==='paused'?'Reanudar':'Pausar'}</button>
     <button type="button" className="button button-secondary" onClick={()=>dispatch({type:'stop'})}>{active.mode==='stopwatch'?'Finalizar cronómetro':'Terminar sesión'}</button>
    </div>
   </>}
   {!active&&last?.mode==='focus'&&last.outcome==='completed'&&<button type="button" className="button button-secondary" onClick={()=>selectMode('break')}>Preparar descanso</button>}
   {!active&&last?.mode==='break'&&last.outcome==='completed'&&<button type="button" className="button button-secondary" onClick={()=>selectMode('focus')}>Preparar otro ciclo de enfoque</button>}
   {error&&<p role="alert">{error}</p>}
  </section>
  <section className="content-card"><div className="section-title"><h2>Revisión de sesiones</h2><span>{state.history.length} registros locales</span></div>
   {!state.history.length?<p className="muted">Tus sesiones terminadas aparecerán aquí.</p>:<ul className="space-rows">{state.history.map(row=><li key={row.id}><div><strong>{labels[row.mode]} · {formatDuration(row.elapsedMs)}</strong><small>{new Date(row.endedAt).toLocaleString()}</small></div><span className="space-role">{row.outcome==='completed'?'Completada':'Interrumpida'}</span></li>)}</ul>}
   <p className="muted">Historial local limitado a 200 sesiones. No se sincroniza entre dispositivos ni sustituye un registro de tiempo certificado.</p>
  </section>
  <FocusRecords profile={profile} history={state.history} onPreferences={onPreferences}/>
 </div>;
}
