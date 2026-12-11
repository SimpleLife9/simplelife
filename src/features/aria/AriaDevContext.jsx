import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
const endpoint='https://kooelfiycieuarlgjonz.supabase.co/functions/v1/simplelife-context-v1';
function enabledHere(){
 if(import.meta.env.VITE_SUPABASE_URL!=='https://iybnjrnysiikbtokyshg.supabase.co')return false;
 const origin=globalThis.location?.origin??'';
 return new Set(['https://phase10-aria-20261210-simplelife-inbox-p2-preview.robvg9.workers.dev','https://phase10-local-qwen-20261211-simplelife-inbox-p2-preview.robvg9.workers.dev']).has(origin)||/^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(origin);
}
export function AriaDevContext({scope}){
 const [result,setResult]=useState(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const current=useRef(null);
 const pending=useRef(null);
 useEffect(()=>()=>{
  current.current?.abort();current.current=null;
  const job=pending.current;pending.current=null;
  if(job)void fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},
   body:JSON.stringify({ticket:job.ticket,mode:'cancel',job_id:job.job_id}),
   redirect:'error',credentials:'omit',cache:'no-store',keepalive:true}).catch(()=>{});
 },[]);
 if(!enabledHere())return null;
 async function consult(mode='count'){
  if(current.current)return;
  const controller=new AbortController();current.current=controller;
  setBusy(true);setError('');setResult(null);
  try{
   const issued=await supabase.rpc('aria_dev_issue_context_ticket',{p_scope:scope});
   if(controller.signal.aborted)return;
   if(issued.error||typeof issued.data!=='string'||!(/^[0-9a-f]{64}$/).test(issued.data))throw Error('ticket_unavailable');
   const response=await fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(mode==='infer'?{ticket:issued.data,mode:'infer'}:{ticket:issued.data}),redirect:'error',credentials:'omit',cache:'no-store',signal:controller.signal});
   if(!response.ok)throw Error('bridge_unavailable');
   const value=await response.json();
   if(value.environment!=='ARIA_DEV'||value.scope!==scope||!Number.isInteger(value.count)||value.count<0||value.count>100)throw Error('invalid_response');
   if(mode==='infer'){
    if(value.mode!=='local_count_inference'||value.model_inference!=='pending'||typeof value.job_id!=='string')throw Error('invalid_response');
    pending.current={ticket:issued.data,job_id:value.job_id};
    const deadline=Date.now()+240000;
    while(Date.now()<deadline&&!controller.signal.aborted){
     await new Promise(resolve=>setTimeout(resolve,2500));
     if(controller.signal.aborted)return;
     const stateResponse=await fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({ticket:issued.data,mode:'status',job_id:value.job_id}),redirect:'error',credentials:'omit',cache:'no-store',signal:controller.signal});
     if(!stateResponse.ok)throw Error('status_unavailable');
     const state=await stateResponse.json();
     if(state.environment!=='ARIA_DEV'||state.mode!=='local_count_inference'||state.count!==value.count)throw Error('invalid_response');
     if(state.status==='completed'){
      if(state.accepted!==true||state.answer!==String(value.count))throw Error('unverified_answer');
      pending.current=null;
      setResult({kind:'model',count:value.count,answer:state.answer});
      return;
     }
     if(state.status!=='queued'&&state.status!=='claimed')throw Error('inference_failed');
    }
    throw Error('inference_timeout');
   }
   if(value.mode!=='read_only_context'||value.model_inference!=='disabled'||typeof value.truncated!=='boolean'||(value.truncated&&value.count!==100))throw Error('invalid_response');
   if(!controller.signal.aborted)setResult({kind:'count',...value});
  }catch{
   const job=pending.current;pending.current=null;
   if(job)void fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({ticket:job.ticket,mode:'cancel',job_id:job.job_id}),redirect:'error',credentials:'omit',cache:'no-store',keepalive:true}).catch(()=>{});
   if(!controller.signal.aborted)setError(mode==='infer'?'Qwen no produjo una respuesta verificada. Puedes usar la consulta local.':'No se confirmó la conexión autorizada con ARIA DEV. No se ejecutó ningún modelo.');
  }
  finally{if(current.current===controller){current.current=null;setBusy(false);}}
 }
 async function revoke(){
  current.current?.abort();const controller=new AbortController();current.current=controller;
  const job=pending.current;pending.current=null;
  setBusy(true);setResult(null);setError('');
  try{
   if(job){const stopped=await fetch(endpoint,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({ticket:job.ticket,mode:'cancel',job_id:job.job_id}),redirect:'error',credentials:'omit',cache:'no-store',signal:controller.signal});if(!stopped.ok)throw Error('cancel_failed');}
   const response=await supabase.rpc('aria_dev_revoke_context_tickets');if(response.error)throw Error('revoke_failed');
  }
  catch{if(!controller.signal.aborted)setError('No se confirmó la revocación. Los permisos pendientes caducan automáticamente.');}
  finally{if(current.current===controller){current.current=null;setBusy(false);}}
 }
 return <section aria-label="Conexión ARIA DEV"><h3>Conexión de prueba con ARIA DEV</h3><p>Consulta solo el total de registros del contexto elegido mediante una autorización de un uso. No se envían títulos, textos, identificadores ni tu sesión. Puedes pedir que Qwen local verifique ese total; puede tardar unos minutos. No se ejecutan acciones.</p>
 <button type="button" className="button button-secondary" disabled={busy} onClick={()=>consult('count')}>Autorizar consulta de total en ARIA DEV</button>
 <button type="button" className="button button-secondary" disabled={busy} onClick={()=>consult('infer')}>Verificar total con Qwen local en ARIA DEV</button>
 <button type="button" className="button button-secondary" onClick={revoke}>Retirar autorización DEV</button>
 {busy&&<p role="status">Comprobando conexión…</p>}
 {result?.kind==='count'&&<p role="status">ARIA DEV confirmó {result.truncated?'más de ':''}{result.count} registros. Sin inferencia externa.</p>}
 {result?.kind==='model'&&<p role="status">Qwen local verificó {result.answer} registros mediante ARIA DEV.</p>}
 {error&&<p role="alert">{error}</p>}
 </section>;
}

