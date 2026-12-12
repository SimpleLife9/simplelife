import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
const labels={tasks:'Tareas pendientes',goals:'Metas activas',areas:'Áreas',projects:'Proyectos',habits:'Hábitos activos'};
export function CanonicalAriaPanel({profile,scope}){
 if(import.meta.env.VITE_SL10R_DEV_CONVERSATION!=='true'||import.meta.env.VITE_SUPABASE_URL!=='https://iybnjrnysiikbtokyshg.supabase.co'||profile.offlineOnly)return null;
 return <Conversation key={profile.id+':'+(scope||'none')} scope={scope}/>;
}
function Conversation({scope}){
 const [question,setQuestion]=useState(''),[shareCount,setShareCount]=useState(false),[consent,setConsent]=useState(false),[busy,setBusy]=useState(false),[answer,setAnswer]=useState(null),[error,setError]=useState('');
 const generation=useRef(0),inFlight=useRef(false);
 useEffect(()=>()=>{generation.current++;},[]);
 async function submit(e){e.preventDefault();if(inFlight.current||!consent||!question.trim()||!navigator.onLine)return;
  const id=++generation.current;inFlight.current=true;setBusy(true);setAnswer(null);setError('');setConsent(false);
  try{const result=await supabase.functions.invoke('sl10r-aria-conversation',{body:{message:question,scope:shareCount&&labels[scope]?scope:'none',consent:true}});
   if(generation.current!==id)return;
   const x=result.data;if(result.error||x?.ok!==true||x.mode!=='conversation_only'||x.provider!=='openrouter'||typeof x.model!=='string'||!x.model.endsWith(':free')||typeof x.text!=='string'||!x.text.trim())throw Error('not_confirmed');
   setAnswer(x);
  }catch{if(generation.current===id)setError('ARIA no confirmó una respuesta. No se ejecutaron herramientas ni misiones.');}
  finally{if(generation.current===id){inFlight.current=false;setBusy(false);}}
 }
 async function revoke(){generation.current++;inFlight.current=false;setBusy(false);setAnswer(null);setQuestion('');setConsent(false);setShareCount(false);
  try{const x=await supabase.rpc('sl10r_revoke_aria_binding');if(x.error)throw Error('unconfirmed');setError('Vínculo local retirado o ya inactivo. La revocación en ARIA requiere confirmación independiente; solicitudes ya firmadas caducan en 60 segundos.');}
  catch{setError('No se confirmó la revocación.');}
 }
 return <section aria-label="Conversación con ARIA DEV"><h3>Conversar con ARIA (DEV)</h3><p>Utiliza el motor existente de ARIA. Esta prueba es solo conversación; no ejecuta herramientas ni acciones. El proveedor gratuito autorizado recibe el texto de la pregunta y, si lo eliges, el total del contexto. No introduzcas información confidencial.</p>
 <form onSubmit={submit}><label>Pregunta <textarea required maxLength={2000} value={question} onChange={e=>{setQuestion(e.target.value);setConsent(false);setAnswer(null);}}/></label>
 {labels[scope]&&<label><input type="checkbox" checked={shareCount} onChange={e=>{setShareCount(e.target.checked);setConsent(false);}}/> Compartir solo el total de {labels[scope]}</label>}
 <label><input type="checkbox" checked={consent} onChange={e=>setConsent(e.target.checked)}/> Autorizo enviar esta pregunta y el contexto seleccionado al modelo gratuito de ARIA.</label>
 <button type="submit" className="button" disabled={busy||!consent||!question.trim()}>Consultar ARIA</button></form>
 <button type="button" className="button button-secondary" onClick={revoke}>Retirar vínculo local</button>
 {busy&&<p role="status">Consultando ARIA…</p>}{error&&<p role="status">{error}</p>}
 {answer&&<><p>{answer.text}</p><small>Respuesta generada por {answer.model}. Verifica sus afirmaciones; no es evidencia de una acción realizada.</small></>}
 </section>;
}
