import {useState} from 'react';
import {supabase} from '../../../lib/supabase.js';
import {usePrivatePagedRows} from '../../../shared/hooks/usePrivatePagedRows.js';

export function ExternalMetricIndicator({profile,link,refreshKey,disabled,runAction}){
 const definitions=usePrivatePagedRows('indicator_definition',profile,refreshKey);
 const bindings=usePrivatePagedRows('external_metric_indicator',profile,refreshKey);
 const [choice,setChoice]=useState('');
 if(definitions.loading||bindings.loading)return <p role="status">Consultando indicadores…</p>;
 if(definitions.localError||bindings.localError)return <p role="alert">No se pudieron consultar los indicadores.</p>;
 const binding=bindings.rows.find(b=>b.id===link.id&&b.owner_user_id===profile.id);
 const available=definitions.rows.filter(i=>i.owner_user_id===profile.id&&i.status==='active'&&i.unit===link.unit);
 const current=available.find(i=>i.id===binding?.indicator_definition_id);
 const selected=available.find(i=>i.id===choice);
 const canAttach=link.status==='active'&&selected&&link.owner_user_id===profile.id;
 async function save(){
  if(disabled||(!binding&&!canAttach))return;
  await runAction(async()=>{
   const table=supabase.from('external_metric_indicator');
   const query=binding
    ?table.delete().eq('id',link.id).eq('owner_user_id',profile.id).eq('indicator_definition_id',binding.indicator_definition_id)
    :table.insert({id:link.id,owner_user_id:profile.id,indicator_definition_id:selected.id,unit:link.unit});
   const {data,error}=await query.select('id,indicator_definition_id');
   if(error||data?.length!==1||data[0].id!==link.id||data[0].indicator_definition_id!==(binding?binding.indicator_definition_id:selected.id)){
    throw Error('No se confirmó el cambio. Actualiza la página antes de reintentar.');
   }
   setChoice('');
  },binding?'Indicador desvinculado.':'Indicador vinculado.');
 }
 if(!binding&&link.status!=='active')return null;
 return <section aria-label="Indicador asociado">
  <h3>Indicador opcional</h3>
  {binding?<p>{current?.title??'Indicador retirado o no disponible'} · {link.unit}{link.status==='revoked'?' · Histórico':''}</p>
   :available.length?<label>Indicador en {link.unit}
    <select value={choice} disabled={disabled} onChange={e=>setChoice(e.target.value)}>
     <option value="">Sin indicador</option>
     {available.map(i=><option key={i.id} value={i.id}>{i.title}</option>)}
    </select></label>:<p>No hay indicadores activos en {link.unit}.</p>}
  {(binding||available.length>0)&&<>
   <button type="button" className="button button-secondary" disabled={disabled||(!binding&&!canAttach)} onClick={save}>
    {binding?'Desvincular indicador':'Vincular indicador'}
   </button>
   <p>La asociación conserva la fuente y el periodo de cada recibo. No crea observaciones ni completa metas.</p>
  </>}
 </section>;
}
