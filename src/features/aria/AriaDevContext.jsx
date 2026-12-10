import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
const endpoint='https://kooelfiycieuarlgjonz.supabase.co/functions/v1/simplelife-context-v1';
function enabledHere(){
 if(import.meta.env.VITE_SUPABASE_URL!=='https://iybnjrnysiikbtokyshg.supabase.co')return false;
 const origin=globalThis.location?.origin??'';
 return origin==='https://phase10-aria-20261210-simplelife-inbox-p2-preview.robvg9.workers.dev'||/^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(origin);
}
export function AriaDevContext({scope}){
 const [result,setResult]=useState(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const current=useRef(null);
 useEffect(()=>()=>{current.current?.abort();current.current=null;},[]);
 if(!enabledHere())return null;
 async function consult(){
  if(current.current)return;
  const controller=new AbortController();current.current=controller;
  setBusy(true);setError('');setResult(null);
  try{
   const issued=await supabase.rpc('aria_dev_issue_context_ticket',{p_scope:scope});
   if(controller.signal.aborted)return;
   if(issued.error||typeof issued.data!=='string'||!(/^[0-9a-f]{64}$/).test(issued.data))throw Error('ticket_unavailable');
   const response=await fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({ticket:issued.data}),redirect:'error',credentials:'omit',cache:'no-store',signal:controller.signal});
   if(!response.ok)throw Error('bridge_unavailable');
   const value=await response.json();
   if(value.environment!=='ARIA_DEV'||value.mode!=='read_only_context'||value.model_inference!=='disabled'||value.scope!==scope||!Number.isInteger(value.count)||value.count<0||value.count>100||typeof value.truncated!=='boolean'||(value.truncated&&value.count!==100))throw Error('invalid_response');
   if(!controller.signal.aborted)setResult(value);
  }catch{if(!controller.signal.aborted)setError('No se confirmó la conexión autorizada con ARIA DEV. No se ejecutó ningún modelo.');}
  finally{if(current.current===controller){current.current=null;setBusy(false);}}
 }
 async function revoke(){
  current.current?.abort();const controller=new AbortController();current.current=controller;
  setBusy(true);setResult(null);setError('');
  try{const response=await supabase.rpc('aria_dev_revoke_context_tickets');if(response.error)throw Error('revoke_failed');}
  catch{if(!controller.signal.aborted)setError('No se confirmó la revocación. Los permisos pendientes caducan automáticamente.');}
  finally{if(current.current===controller){current.current=null;setBusy(false);}}
 }
 return <section aria-label="Conexión ARIA DEV"><h3>Conexión de prueba con ARIA DEV</h3><p>Consulta solo el total de registros del contexto elegido mediante una autorización de un uso. No se envían títulos, textos, identificadores ni tu sesión. No se llama a modelos ni se ejecutan acciones.</p>
 <button type="button" className="button button-secondary" disabled={busy} onClick={consult}>Autorizar consulta de total en ARIA DEV</button>
 <button type="button" className="button button-secondary" onClick={revoke}>Retirar autorización DEV</button>
 {busy&&<p role="status">Comprobando conexión…</p>}
 {result&&<p role="status">ARIA DEV confirmó {result.truncated?'más de ':''}{result.count} registros. Sin inferencia externa.</p>}
 {error&&<p role="alert">{error}</p>}
 </section>;
}
