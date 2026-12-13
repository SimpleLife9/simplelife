import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
const labels={tasks:'Tareas pendientes',goals:'Metas activas',areas:'Áreas',projects:'Proyectos',habits:'Hábitos activos',agenda:'Eventos confirmados de la agenda (sin expandir recurrencias)'};
export function CanonicalAriaPanel({profile,scope}){
 if(import.meta.env.VITE_SUPABASE_URL!=='https://iybnjrnysiikbtokyshg.supabase.co'||profile.offlineOnly)return null;
 return <Conversation key={profile.id+':'+(scope||'none')}/>;
}
function Conversation(){
 const [question,setQuestion]=useState(''),[context,setContext]=useState('none'),[consent,setConsent]=useState(false),[busy,setBusy]=useState(false),[answer,setAnswer]=useState(null),[error,setError]=useState('');
 const generation=useRef(0),inFlight=useRef(false);
 useEffect(()=>()=>{generation.current++;},[]);
 async function submit(e){e.preventDefault();if(revoking||inFlight.current||!consent||!question.trim()||!navigator.onLine)return;
  const id=++generation.current;inFlight.current=true;setBusy(true);setAnswer(null);setError('');setConsent(false);
  try{const result=await supabase.functions.invoke('sl10r-aria-conversation',{body:{message:question,scope:context,consent:true}});
   if(generation.current!==id)return;
   const x=result.data;if(result.error||x?.ok!==true||x.mode!=='conversation_only'||x.provider!=='openrouter'||typeof x.model!=='string'||x.model!=='meta/muse-ember-1.1:free'||typeof x.text!=='string'||!x.text.trim())throw Error('not_confirmed');
   setAnswer(x);
  }catch{if(generation.current===id)setError('ARIA no confirmó una respuesta. No se ejecutaron herramientas ni misiones.');}
  finally{if(generation.current===id){inFlight.current=false;setBusy(false);}}
 }
 const [revoking,setRevoking]=useState(false);
 async function revoke(){
  if(revoking)return;
  const id=++generation.current;inFlight.current=false;setBusy(false);setRevoking(true);
  setAnswer(null);setQuestion('');setConsent(false);setContext('none');setError('');
  let local=false;
  try{
   const x=await supabase.rpc('sl10r_revoke_aria_binding');
   if(x.error||typeof x.data!=='boolean')throw Error('local');
   local=true;
   if(id!==generation.current)return;
   const result=await supabase.functions.invoke('sl10r-aria-conversation',{body:{action:'sync_revocation'}});
   if(result.error||result.data?.revoked!==true)throw Error('remote');
   if(id===generation.current)setError('Vínculo retirado en SimpleLife y ARIA.');
  }catch{
   if(id===generation.current)setError(local?'Vínculo local inactivo. ARIA no confirmó la retirada. Puedes volver a pulsar Retirar vínculo para reintentar.':'No se pudo confirmar la retirada en SimpleLife.');
  }finally{if(id===generation.current)setRevoking(false);}
 }
 return <section aria-label="Conversación con ARIA DEV"><h3>Conversar con ARIA (DEV)</h3><p>Utiliza el motor existente de ARIA. Esta prueba es solo conversación; no ejecuta herramientas ni acciones. La ruta candidata de OpenRouter (Meta Muse Ember 1.1 en Google Vertex) solo podrá recibir el texto de la pregunta y, si lo eliges, el total del contexto. No introduzcas información confidencial.</p>
 <form onSubmit={submit}><label>Pregunta <textarea disabled={busy} required maxLength={2000} value={question} onChange={e=>{setQuestion(e.target.value);setConsent(false);setAnswer(null);}}/></label>
 <label>Compartir un recuento (hasta 100)
 <select disabled={busy} value={context} onChange={e=>{setContext(e.target.value);setConsent(false);setAnswer(null);}}>
 <option value="none">Sin datos de SimpleLife</option>
 {Object.entries(labels).map(([key,label])=><option key={key} value={key}>{label}</option>)}
 </select></label>
 <label><input type="checkbox" disabled={busy} checked={consent} onChange={e=>setConsent(e.target.checked)}/> Autorizo enviar esta pregunta y el contexto seleccionado al modelo gratuito de ARIA.</label>
 <button type="submit" className="button" disabled={busy||revoking||!consent||!question.trim()}>Consultar ARIA</button></form>
 <button type="button" className="button button-secondary" disabled={revoking} onClick={revoke}>{revoking?'Retirando vínculo…':'Retirar vínculo'}</button>
 {busy&&<p role="status">Consultando ARIA…</p>}{error&&<p role="status">{error}</p>}
 {answer&&<><p>{answer.text}</p><small>Respuesta generada por {answer.model}. Verifica sus afirmaciones; no es evidencia de una acción realizada.</small></>}
 </section>;
}
