import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../../lib/supabase.js';
import {uuidv7} from '../../../lib/uuidv7.js';
import {assessStoredMetricReceipt} from '../../integrations/domain/externalMetrics.js';
import {usePrivatePagedRows} from '../../../shared/hooks/usePrivatePagedRows.js';
const options={closed_sales_total:{label:'Ventas estimadas por periodo',source:'battlecruiser'},closed_jornada_sales:{label:'Ventas estimadas por jornada',source:'battlecruiser'},inventory_value:{label:'Valor de inventario',source:'battlecruiser'},payable_contact_total:{label:'Deuda pendiente por contacto',source:'cuevacoin'}};
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const today=()=>new Date().toISOString().slice(0,10);
const initial=()=>({criterion:'',metric:'inventory_value',scope:'',jornada:'',unit:'CUP'});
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
 const [receipts,setReceipts]=useState([]),[receiptError,setReceiptError]=useState(false),[receiptReady,setReceiptReady]=useState(false),[form,setForm]=useState(initial),[selected,setSelected]=useState(''),[from,setFrom]=useState(today),[to,setTo]=useState(today),[challenge,setChallenge]=useState(''),[receipt,setReceipt]=useState(''),[status,setStatus]=useState(''),[working,setWorking]=useState(false);
 const generation=useRef(0);
 const [online,setOnline]=useState(()=>navigator.onLine);
 useEffect(()=>{const change=()=>setOnline(navigator.onLine);window.addEventListener('online',change);window.addEventListener('offline',change);return()=>{window.removeEventListener('online',change);window.removeEventListener('offline',change);generation.current++;};},[]);
 useEffect(()=>{let alive=true;setReceipts([]);setReceiptError(false);setReceiptReady(false);if(!online||profile.offlineOnly)return;supabase.from('external_metric_receipt').select(receiptFields).eq('owner_user_id',profile.id).order('received_at',{ascending:false}).order('id',{ascending:false}).limit(50).then(({data,error})=>{if(!alive)return;setReceiptError(Boolean(error));setReceipts(error?[]:data??[]);setReceiptReady(!error);},()=>{if(alive)setReceiptError(true);});return()=>{alive=false;};},[profile.id,profile.offlineOnly,online,refreshKey]);
 const ready=online&&!profile.offlineOnly&&!links.loading&&!criteria.loading&&!links.localError&&!criteria.localError&&receiptReady&&!receiptError;
 const selectedLink=links.rows.find(x=>x.id===selected);
 const selectedCriterion=criteria.rows.find(x=>x.id===selectedLink?.success_criterion_id);
 const currentReceipt=receipts.find(r=>r.link_id===selected&&r.period_start===from&&r.period_end===to);
 const assessment=ready?assessStoredMetricReceipt(currentReceipt,selectedLink,selectedCriterion,{ownerId:profile.id,from,to,now:new Date().toISOString(),sourceReceiptVerified:true}):'unavailable';
 const assessmentLabel={threshold_met:'El último recibo del periodo alcanza el umbral configurado. No completa la meta automáticamente.',threshold_not_met:'El último recibo del periodo aún no alcanza el umbral configurado.',historical:'Recibo histórico o criterio vencido; solicita una nueva lectura.',estimate:'Estimación de origen: no demuestra que el criterio esté cumplido.',different_period:'El recibo no corresponde al periodo seleccionado.',unavailable:'Sin evidencia vigente confirmada para este criterio y periodo.'}[assessment];

 function change(k,v){setForm(x=>({...x,[k]:v}));}
 function clear(){generation.current++;setWorking(false);setChallenge('');setReceipt('');setStatus('');}
 async function create(ev){ev.preventDefault();if(!ready||busy||working)return;
  const o=options[form.metric],chosen=criteria.rows.find(x=>x.id===form.criterion&&x.status==='active'&&x.unit===form.unit&&['gte','lte'].includes(x.comparison));
  if(!o||!chosen||!uuid.test(form.scope)||(form.metric==='closed_jornada_sales'&&!uuid.test(form.jornada)))return;
  const scope=o.source==='cuevacoin'?{contactId:form.scope.toLowerCase()}:{warehouseId:form.scope.toLowerCase(),...(form.metric==='closed_jornada_sales'?{jornadaId:form.jornada.toLowerCase()}:{})};
  const id=uuidv7();
  const ok=await runAction(async()=>{const x=await supabase.from('external_metric_link').insert({id,owner_user_id:profile.id,success_criterion_id:chosen.id,source:o.source,metric:form.metric,source_scope:scope,unit:form.unit}).select('id');if(x.error||x.data?.length!==1)throw Error('No se confirmó el vínculo.');},'Vínculo creado. Pendiente de lectura autorizada.');
  if(ok){clear();setSelected(id);setForm(initial());}
 }
 async function call(action){
  if(!ready||busy||working||selectedLink?.status!=='active')return;
  const ticket=++generation.current;setWorking(true);setStatus('');
  try{
   const payload=action==='issue'?{action,linkId:selected,from,to}:{action,linkId:selected,challengeEnvelope:JSON.parse(challenge),receiptEnvelope:JSON.parse(receipt)};
   if(action==='issue') {setChallenge('');setReceipt('');}
   const x=await supabase.functions.invoke('sl11-external-metrics',{body:payload});
   if(ticket!==generation.current)return;
   if(x.error)throw Error('No confirmado');
   if(action==='issue'){
    if(!x.data?.challenge||typeof x.data.signature!=='string')throw Error('No confirmado');
    setChallenge(JSON.stringify(x.data));setStatus('Desafío generado. Autoriza la lectura en la aplicación de origen; caduca en cinco minutos.');
   }else{
    if(!uuid.test(x.data?.receiptId||''))throw Error('No confirmado');
    setChallenge('');setReceipt('');setStatus('Recibo de fuente confirmado.');
    await runAction(async()=>{},'Recibo verificado.');
   }
  }catch{if(ticket===generation.current)setStatus('Lectura no confirmada. No se ha registrado un valor ni un cero.');}
  finally{if(ticket===generation.current)setWorking(false);}
 }
 async function revoke(){if(!ready||!selectedLink||working||busy||selectedLink.status!=='active')return;clear();
  await runAction(async()=>{const x=await supabase.from('external_metric_link').update({status:'revoked'}).eq('id',selected).eq('owner_user_id',profile.id).select('status');if(x.error||x.data?.length!==1||x.data[0].status!=='revoked')throw Error('Revocación no confirmada.');},'Vínculo revocado. Los recibos anteriores son históricos.');
 }
 return <section className="today-insight-card" aria-label="Métricas externas"><h2>Métricas externas (DEV)</h2><p>Vincula un criterio propio con una lectura específica. El vínculo no da acceso a la cuenta de origen. Solo se muestran recibos autenticados; no se completan metas automáticamente.</p>
 {!ready&&<p role="status">Lecturas externas no disponibles. Comprueba conexión y configuración de DEV.</p>}
 <form onSubmit={create}><label>Métrica <select value={form.metric} onChange={e=>setForm(x=>({...x,metric:e.target.value,unit:e.target.value==='payable_contact_total'?x.unit:'CUP',scope:'',jornada:'',criterion:''}))}>{Object.entries(options).map(([k,v])=><option key={k} value={k}>{v.label}</option>)}</select></label>
 <label>Moneda <select value={form.unit} onChange={e=>setForm(x=>({...x,unit:e.target.value,criterion:''}))}>{(form.metric==='payable_contact_total'?['CUP','USD','EUR']:['CUP']).map(u=><option key={u}>{u}</option>)}</select></label>
 <label>Criterio de meta <select required value={form.criterion} onChange={e=>change('criterion',e.target.value)}><option value="">Elegir</option>{criteria.rows.filter(x=>x.status==='active'&&x.unit===form.unit&&['gte','lte'].includes(x.comparison)).map(x=><option key={x.id} value={x.id}>{x.title}</option>)}</select></label>
 <p>Busca el identificador en la página de autorización de la fuente: <a href={form.metric==='payable_contact_total'?'https://cuevacoin.robvg9.workers.dev/sl11-consent.html':'https://battlecruiser.robvg9.workers.dev/sl11-consent.html'} target="_blank" rel="noopener noreferrer">Abrir fuente</a>.</p><label>{form.metric==='payable_contact_total'?'ID de contacto autorizado':'ID de almacén autorizado'} <input required value={form.scope} onChange={e=>change('scope',e.target.value)} maxLength={36}/></label>
 {form.metric==='closed_jornada_sales'&&<label>ID de jornada <input required maxLength={36} value={form.jornada} onChange={e=>change('jornada',e.target.value)}/></label>}
 <button type="submit" className="button" disabled={!ready||busy||working}>Crear vínculo</button></form>
 <label>Vínculo <select value={selected} onChange={e=>{clear();setSelected(e.target.value);}}><option value="">Elegir</option>{links.rows.map(x=><option key={x.id} value={x.id}>{options[x.metric]?.label??x.metric} · {criteria.rows.find(c=>c.id===x.success_criterion_id)?.title??'Criterio'} · {x.status==='revoked'?'Revocado':'Pendiente de lectura'}</option>)}</select></label>
 {ready&&selectedLink&&<><p>{selectedLink.status==='revoked'?'Revocado':'Vínculo activo, la autorización se verifica en origen para cada lectura.'}</p>
 <label>Inicio <input type="date" value={from} onChange={e=>{clear();setFrom(e.target.value);}}/></label><label>Fin <input type="date" value={to} min={from} max={today()} onChange={e=>{clear();setTo(e.target.value);}}/></label>
 <button className="button" type="button" disabled={working||busy||selectedLink.status!=='active'} onClick={()=>call('issue')}>Generar desafío</button>
 {challenge&&<><label>Desafío firmado (copiar en la página de autorización de origen) <textarea readOnly value={challenge}/></label><label>Recibo firmado de origen <textarea value={receipt} maxLength={24000} onChange={e=>setReceipt(e.target.value)}/></label><button className="button" type="button" disabled={working||busy||!receipt||selectedLink.status!=='active'} onClick={()=>call('redeem')}>Verificar recibo</button></>}
 <button className="button button-secondary" type="button" disabled={working||busy||selectedLink.status!=='active'} onClick={revoke}>Revocar vínculo</button>
 <p role="status">{assessmentLabel}</p><h3>Recibos recientes (hasta 50 en la cuenta)</h3>{receipts.filter(r=>r.link_id===selected).length?receipts.filter(r=>r.link_id===selected).map(r=><p key={r.id}>{formatAmount(r.value_minor,r.unit)} · {r.period_start} – {r.period_end} · {r.quality==='source_reported_estimate'?'Estimación de origen':'Informado por fuente'} · {r.observed_at} · Histórico; no certifica por sí solo vigencia ni meta cumplida.</p>):<p>Sin recibos confirmados.</p>}</>}
 {status&&<p role="status">{status}</p>}
 </section>;
}
