import {useEffect,useState} from 'react';
import {supabase} from '../../lib/supabase.js';
import {collectPrivatePages} from './collectPrivatePages.js';
const keyColumns={progress_requirement_state:['id','prerequisite_node_id'],habit_revision:['habit_id','version'],habit_goal_link:['habit_id','goal_id'],habit_pattern_feedback:['habit_id','habit_version','pattern_key']};
export function usePrivatePagedRows(table,profile,refreshKey,configure=null){
 const [state,setState]=useState({owner:null,rows:[],loading:true,localError:''});
 const [online,setOnline]=useState(()=>globalThis.navigator?.onLine!==false);
 useEffect(()=>{const onChange=()=>setOnline(globalThis.navigator?.onLine!==false);window.addEventListener('online',onChange);window.addEventListener('offline',onChange);return()=>{window.removeEventListener('online',onChange);window.removeEventListener('offline',onChange);};},[]);
 useEffect(()=>{
  let alive=true;const owner=profile?.id;
  setState({owner,rows:[],loading:!!owner&&online&&!profile.offlineOnly,localError:''});
  if(!owner||!online||profile.offlineOnly)return;
  const columns=keyColumns[table]||['id'];
  collectPrivatePages(async(from,to)=>{
    let q=supabase.from(table).select('*').eq('owner_user_id',owner);
    if(configure)q=configure(q);
    for(const col of columns)q=q.order(col,{ascending:true});
    return await q.range(from,to);
  },row=>JSON.stringify(columns.map(c=>row[c]))).then(rows=>{if(alive)setState({owner,rows,loading:false,localError:''});}).catch(error=>{if(alive)setState({owner,rows:[],loading:false,localError:error.message||'No se pudo consultar el historial completo.'});});
  return()=>{alive=false;};
 },[table,profile?.id,profile?.offlineOnly,online,refreshKey]);
 if(state.owner!==profile?.id||!online||profile?.offlineOnly)return {rows:[],loading:!!profile?.id&&online&&!profile?.offlineOnly,localError:!online?'Sin conexión. Historial privado no disponible.':''};
 return state;
}
