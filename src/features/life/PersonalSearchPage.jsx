import {useEffect,useRef,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
const labels={area:'Área',goal:'Meta',subgoal:'Submeta',project:'Proyecto',milestone:'Hito',task:'Tarea',note:'Nota o idea',list:'Lista',list_item:'Elemento de lista',habit:'Hábito',exercise:'Ejercicio',routine:'Rutina',workout:'Entrenamiento'};
export function PersonalSearchPage({profile,onOpen}){
 const [query,setQuery]=useState('');
 const [rows,setRows]=useState([]);
 const [status,setStatus]=useState('idle');
 const sequence=useRef(0);
 useEffect(()=>{sequence.current++;setRows([]);setStatus('idle');return()=>{sequence.current++;};},[profile.id]);
 const search=async e=>{
   e.preventDefault();
   const term=query.trim();if(term.length<2||term.length>100||profile.offlineOnly||globalThis.navigator?.onLine===false)return;
   const token=++sequence.current;setRows([]);setStatus('loading');
   try{const {data,error}=await supabase.rpc('search_personal_records',{p_query:term,p_limit:50});if(error)throw error;if(token===sequence.current){setRows(Array.isArray(data)?data:[]);setStatus('ready');}}
   catch{if(token===sequence.current)setStatus('error');}
 };
 return <section className="today-insight-card" aria-label="Búsqueda personal">
   <h2>Encuentra algo en Mi vida</h2>
   <p>Áreas, metas, submetas, proyectos, hitos, tareas, notas, ideas, listas y sus elementos, hábitos y entrenamiento. Busca en los registros de tu cuenta, incluidos los archivados.</p>
   <form role="search" onSubmit={search}><label>Buscar en Mi vida <input type="search" value={query} maxLength={100} onChange={e=>{sequence.current++;setQuery(e.target.value);setRows([]);setStatus('idle');}}/></label><button type="submit" className="button" disabled={query.trim().length<2||status==='loading'||profile.offlineOnly}>Buscar registros</button></form>
   {status==='loading'&&<p role="status">Buscando…</p>}
   {status==='error'&&<p role="alert">No se pudo buscar en el servidor. No se muestran resultados incompletos.</p>}
   {status==='ready'&&<p role="status">{rows.length?rows.length+(rows.length===50?'+ (refina la búsqueda)':'')+' resultados':'No hay coincidencias.'}</p>}
   {rows.map(row=><article className="today-progress-row" key={row.kind+':'+row.record_id}><div className="today-progress-copy"><small>{labels[row.kind]||row.kind}{row.archived?' · Archivado':''}</small><strong>{row.title}</strong>{row.detail&&<p>{row.detail}</p>}</div><button type="button" className="text-button" onClick={()=>onOpen(row)}>Abrir sección</button></article>)}
 </section>;
}
