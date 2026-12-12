import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../../lib/supabase.js';
import {uuidv7} from '../../../lib/uuidv7.js';
import {validSelection,sameScope,matchesChallenge,pack,matchesMessage,channelName,bridgeUrl} from '../../integrations/domain/sl11-window.mjs';
import {assessStoredMetricReceipt} from '../../integrations/domain/externalMetrics.js';
import {usePrivatePagedRows} from '../../../shared/hooks/usePrivatePagedRows.js';
const options={closed_sales_total:{label:'Ventas estimadas por periodo',source:'battlecruiser'},closed_jornada_sales:{label:'Ventas estimadas por jornada',source:'battlecruiser'},inventory_value:{label:'Valor de inventario',source:'battlecruiser'},payable_contact_total:{label:'Deuda pendiente por contacto',source:'cuevacoin'}};
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const today=()=>new Date().toISOString().slice(0,10);
const initial=()=>({criterion:'',metric:'inventory_value',unit:'CUP'});
const receiptFields='id,owner_user_id,link_id,period_start,period_end,observed_at,received_at,value_minor,unit,quality';
const formatAmount=(value,unit)=>{
 try{const n=BigInt(value);return (n/100n).toString()+'.'+(n%100n).toString().padStart(2,'0')+' '+unit;}catch{return 'No disponible';}
};
// Hidden unless the DEV build explicitly opts in. Creating a link is not
// a connection: only a trusted server receipt may establish source evidence.
export function ExternalMetricsPanel(props){
 if(import.meta.env.VITE_SUPABASE_URL!=='https://iybnjrnysiikbtokyshg.supabase.co')return null;
 return <MetricsBody key={props.profile.id} {...props}/>;
}
function MetricsBody({profile,refreshKey,runAction,busy}){
 const links=usePrivatePagedRows('external_metric_link',profile,refreshKey),criteria=usePrivatePagedRows('success_criterion',profile,refreshKey);
 const [receipts,setReceipts]=useState([]),[receiptError,setReceiptError]=useState(false),[receiptReady,setReceiptReady]=useState(false),[form,setForm]=useState(initial),[selected,setSelected]=useState(''),[from,setFrom]=useState(today),[to,setTo]=useState(today),[status,setStatus]=useState(''),[working,setWorking]=useState(false);
 const generation=useRef(0),flow=useRef(null);
 const [online,setOnline]=useState(()=>navigator.onLine);
 useEffect(()=>{const change=()=>setOnline(navigator.onLine);window.addEventListener('online',change);window.addEventListener('offline',change);return()=>{window.removeEventListener('online',change);window.removeEventListener('offline',change);generation.current++;stopFlow();};},[]);
 useEffect(()=>{let alive=true;setReceipts([]);setReceiptError(false);setReceiptReady(false);if(!online||profile.offlineOnly)return;if(!selected){setReceiptReady(true);return;}supabase.from('external_metric_receipt').select(receiptFields).eq('owner_user_id',profile.id).eq('link_id',selected).order('received_at',{ascending:false}).order('id',{ascending:false}).limit(50).then(({data,error})=>{if(!alive)return;setReceiptError(Boolean(error));setReceipts(error?[]:data??[]);setReceiptReady(!error);},()=>{if(alive)setReceiptError(true);});return()=>{alive=false;};},[profile.id,profile.offlineOnly,online,refreshKey,selected]);
 const ready=online&&!profile.offlineOnly&&!links.loading&&!links.localError;
 const selectedLink=links.rows.find(x=>x.id===selected);
 const selectedCriterion=criteria.rows.find(x=>x.id===selectedLink?.success_criterion_id);
 const currentReceipt=receipts.find(r=>r.link_id===selected&&r.period_start===from&&r.period_end===to);
 const [clock,setClock]=useState(()=>Date.now());
 useEffect(()=>{const tick=setInterval(()=>setClock(Date.now()),30000);return()=>clearInterval(tick);},[]);
 const assessment=ready&&receiptReady&&!receiptError?assessStoredMetricReceipt(currentReceipt,selectedLink,selectedCriterion,{ownerId:profile.id,from,to,now:new Date(Math.max(clock,Date.now())).toISOString(),sourceReceiptVerified:true}):'unavailable';
 const assessmentLabel={threshold_met:'El último recibo del periodo alcanza el umbral configurado. No completa la meta automáticamente.',threshold_not_met:'El último recibo del periodo aún no alcanza el umbral configurado.',historical:'Recibo histórico o criterio vencido; solicita una nueva lectura.',estimate:'Estimación de origen: no demuestra que el criterio esté cumplido.',different_period:'El recibo no corresponde al periodo seleccionado.',unavailable:'Sin evidencia vigente confirmada para este criterio y periodo.'}[assessment];

 function change(k,v){setForm(x=>({...x,[k]:v}));}
 function stopFlow(close=true){const f=flow.current;if(!f)return;flow.current=null;clearTimeout(f.timer);if(close)try{f.channel.postMessage(pack(f.req,'cancel'))}catch{}f.channel.close();}
 function clear(){generation.current++;stopFlow();setWorking(false);setStatus('');}
 function connect(ev,existing=null){
  ev.preventDefault();if(!ready||busy||working||flow.current)return;
  const criterionId=existing?existing.success_criterion_id:(form.criterion||null);
  const chosen=criteria.rows.find(x=>x.id===criterionId&&x.status==='active'&&x.unit===(existing?.unit||form.unit)&&['gte','lte'].includes(x.comparison));
  const metric=existing?.metric||form.metric,o=options[metric],unit=existing?.unit||form.unit;
  if(!o||criterionId&&!chosen||existing&&existing.status!=='active'){setStatus('El criterio elegido no está disponible. Puedes conectar sin criterio.');return}
  let req,channel,peer;try{req={flow:crypto.randomUUID(),destination:location.origin,source:o.source,metric,unit};channel=new BroadcastChannel(channelName(req));peer=window.open(bridgeUrl(req),'_blank','popup,width=560,height=740');}catch{}
  if(!peer||!channel){channel?.close();setStatus('Permite abrir la ventana de autorización y vuelve a pulsar Conectar.');return}
  const f={req,channel,stage:'selection',bridgeReady:false,linkId:null,challenge:null,selection:null,handler:null,timer:null};
  flow.current=f;setWorking(true);setStatus('Abre la aplicación de origen desde la ventana de conexión y autoriza la lectura.');
  const active=()=>flow.current===f;
  const send=(type,payload=null)=>channel.postMessage(pack(req,type,payload));
  const finish=(message,{notify='error',close=false}={})=>{if(!active())return;if(notify)try{send(notify)}catch{}stopFlow(close);setWorking(false);setStatus(message);};
  f.handler=async e=>{
   if(!active())return;
   if(matchesMessage(e.data,req,'ready')){f.bridgeReady=true;send('ack');return}
   if(!f.bridgeReady)return;
   if(matchesMessage(e.data,req,'cancel')){finish('Conexión cancelada. No se ha confirmado una lectura.',{notify:null,close:true});return}
   if(matchesMessage(e.data,req,'error')){finish('La fuente no confirmó la lectura. Puedes volver a intentarlo.',{notify:null});return}
   if(matchesMessage(e.data,req,'selection')&&f.stage==='selection'){
    const s=e.data.payload;f.stage='issuing';
    try{
     if(!validSelection(req,s)||s.to>today()||existing&&!sameScope(existing.source_scope,s.scope))throw Error('invalid_scope');
     const previous=existing||links.rows.find(l=>l.status==='active'&&(l.success_criterion_id??null)===criterionId&&l.source===req.source&&l.metric===metric&&l.unit===unit&&sameScope(l.source_scope,s.scope));
     let id=previous?.id;
     if(!id){id=uuidv7();const inserted=await supabase.from('external_metric_link').insert({id,owner_user_id:profile.id,success_criterion_id:criterionId,source:req.source,metric,source_scope:s.scope,unit}).select('id');if(inserted.error||inserted.data?.length!==1||inserted.data[0].id!==id)throw Error('link_unavailable');}
     if(!active())return;f.linkId=id;f.selection=s;setSelected(id);setFrom(s.from);setTo(s.to);
     const issued=await supabase.functions.invoke('sl11-external-metrics',{body:{action:'issue',linkId:id,from:s.from,to:s.to}});
     if(!active())return;
     if(issued.error||!matchesChallenge(req,s,issued.data?.challenge)||typeof issued.data.signature!=='string')throw Error('challenge_unavailable');
     f.challenge=issued.data;f.stage='receipt';send('challenge',f.challenge);
    }catch{finish('No se pudo preparar la lectura autorizada. Comprueba el criterio, periodo y recurso.');}
    return;
   }
   if(matchesMessage(e.data,req,'receipt')&&f.stage==='receipt'){
    f.stage='redeeming';
    try{
     const envelope=e.data.payload;
     if(!matchesChallenge(req,f.selection,envelope?.receipt)||envelope.receipt.nonce!==f.challenge.challenge.nonce)throw Error('receipt_mismatch');
     const result=await supabase.functions.invoke('sl11-external-metrics',{body:{action:'redeem',linkId:f.linkId,challengeEnvelope:f.challenge,receiptEnvelope:envelope}});
     if(!active())return;if(result.error||!uuid.test(result.data?.receiptId||''))throw Error('unconfirmed');
     finish('¡Lectura conectada y verificada!',{notify:'complete'});await runAction(async()=>{},'Recibo verificado.');
    }catch{finish('La lectura no fue confirmada. No se registró un valor sin verificar.');}
   }
  };
  channel.addEventListener('message',f.handler);
  f.timer=setTimeout(()=>finish('La conexión caducó. Pulsa Conectar para volver a intentarlo.',{close:true}),10*60*1000);
 }
 async function revoke(){if(!ready||!selectedLink||working||busy||selectedLink.status!=='active')return;clear();
  await runAction(async()=>{const x=await supabase.from('external_metric_link').update({status:'revoked'}).eq('id',selected).eq('owner_user_id',profile.id).select('status');if(x.error||x.data?.length!==1||x.data[0].status!=='revoked')throw Error('Revocación no confirmada.');},'Vínculo revocado. Los recibos anteriores son históricos.');
 }
 return <section className="today-insight-card" aria-label="Métricas externas"><h2>Métricas externas (DEV)</h2><p>Conecta la aplicación de origen y autoriza la lectura del recurso que elijas. No necesitas crear metas ni criterios. SimpleLife verifica la respuesta automáticamente.</p>
 {!ready&&<p role="status">Lecturas externas no disponibles. Comprueba conexión y configuración de DEV.</p>}
 <form onSubmit={connect}><fieldset disabled={working||busy}><label>Métrica <select value={form.metric} onChange={e=>setForm(x=>({...x,metric:e.target.value,unit:e.target.value==='payable_contact_total'?x.unit:'CUP',criterion:''}))}>{Object.entries(options).map(([k,v])=><option key={k} value={k}>{v.label}</option>)}</select></label>
 <label>Moneda <select value={form.unit} onChange={e=>setForm(x=>({...x,unit:e.target.value,criterion:''}))}>{(form.metric==='payable_contact_total'?['CUP','USD','EUR']:['CUP']).map(u=><option key={u}>{u}</option>)}</select></label>
 <details><summary>Asociar a una meta (opcional)</summary><label>Criterio de meta <select value={form.criterion} onChange={e=>change('criterion',e.target.value)}><option value="">Sin criterio de meta</option>{criteria.rows.filter(x=>x.status==='active'&&x.unit===form.unit&&['gte','lte'].includes(x.comparison)).map(x=><option key={x.id} value={x.id}>{x.title}</option>)}</select></label></details>
 <button type="submit" className="button" disabled={!ready||busy||working}>Conectar {form.metric==='payable_contact_total'?'CuevaCoin':'BattleCruiser'}</button></fieldset></form>
 {working&&<button type="button" className="button button-secondary" onClick={()=>{clear();setStatus('Conexión cancelada.');}}>Cancelar conexión</button>}
 <label>Vínculo <select disabled={working} value={selected} onChange={e=>{clear();setSelected(e.target.value);}}><option value="">Elegir</option>{links.rows.map(x=><option key={x.id} value={x.id}>{options[x.metric]?.label??x.metric} · {criteria.rows.find(c=>c.id===x.success_criterion_id)?.title??'Sin meta'} · {x.status==='revoked'?'Revocado':'Activo · '+x.unit}</option>)}</select></label>
 {ready&&selectedLink&&<><p>{selectedLink.status==='revoked'?'Revocado':'Vínculo activo, la autorización se verifica en origen para cada lectura.'}</p>
 <label>Inicio <input disabled={working} type="date" value={from} onChange={e=>{clear();setFrom(e.target.value);}}/></label><label>Fin <input disabled={working} type="date" value={to} min={from} max={today()} onChange={e=>{clear();setTo(e.target.value);}}/></label>
 <button className="button" type="button" disabled={working||busy||selectedLink.status!=='active'} onClick={e=>connect(e,selectedLink)}>Actualizar lectura en origen</button>
 <button className="button button-secondary" type="button" disabled={working||busy||selectedLink.status!=='active'} onClick={revoke}>Revocar vínculo</button>
 <p role="status">{selectedLink.success_criterion_id?assessmentLabel:'Lectura independiente, sin criterio de meta.'}</p><h3>Recibos recientes (hasta 50 por vínculo)</h3>
 {receiptError?<p role="alert">Falló la consulta de recibos. El saldo es desconocido.</p>:!receiptReady?<p role="status">Consultando recibos…</p>:receipts.filter(r=>r.link_id===selected).length?receipts.filter(r=>r.link_id===selected).map(r=><p key={r.id}>{selectedLink.source==='cuevacoin'?'CuevaCoin · FORTUNA':'BattleCruiser'} · {formatAmount(r.value_minor,r.unit)}{selectedLink.source==='cuevacoin'&&String(r.value_minor)==='0'?' (sin deuda abierta en esta moneda al consultar)':''} · {r.period_start} – {r.period_end} · {r.quality==='source_reported_estimate'?'Estimación de origen':'Informado por fuente'} · {r.observed_at} · {selectedLink.status==='active'&&r.id===currentReceipt?.id&&Date.parse(r.observed_at)<=clock&&clock-Date.parse(r.observed_at)<=86400000?'Última lectura del periodo, hace menos de 24 h':'Histórico'}. No completa metas.</p>):<p>Sin recibos confirmados para este vínculo. Aún se desconoce el valor.</p>}</>}
 {status&&<p role="status">{status}</p>}
 </section>;
}
