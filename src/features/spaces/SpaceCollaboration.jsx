import { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';
import { canSpaceAction } from './domain/permissions.js';

const actions=['view','edit','assign','comment','respond','complete','administer'];
const labels={view:'Consultar',edit:'Editar',assign:'Asignar',comment:'Comentar',respond:'Responder',complete:'Completar',administer:'Administrar'};

export function SpaceCollaboration({spaceId,profileId,role,members,tasks,lists,runAction,busy}){
 const [items,setItems]=useState(null),[comments,setComments]=useState(null),[acl,setAcl]=useState(null),[failed,setFailed]=useState(false);
 const [target,setTarget]=useState(''),[listId,setListId]=useState(''),[subject,setSubject]=useState(''),[action,setAction]=useState('view'),[effect,setEffect]=useState('deny');
 const targets=[...tasks.map(t=>({key:'task:'+t.id,type:'task',id:t.id,label:'Tarea: '+t.title})),...lists.map(l=>({key:'list:'+l.id,type:'list',id:l.id,label:'Lista: '+l.title}))];
 const chosen=targets.find(t=>t.key===target)||targets[0];
 const chosenList=lists.find(l=>l.id===listId)||lists[0];
 const peers=members.filter(m=>m.profile_id!==profileId&&m.role!=='owner');
 const canManage=['owner','admin'].includes(role);
 const can=(act,type,id)=>canSpaceAction(role,act,(acl||[]).filter(a=>a.subject_profile_id===profileId&&a.object_type===type&&a.object_id===id));
 useEffect(()=>{
  let active=true;
  Promise.all([
   supabase.from('shared_list_item').select('id,list_id,title,quantity,status').eq('space_id',spaceId).order('created_at').limit(200),
   supabase.from('space_comment').select('id,object_type,object_id,body,author_profile_id,created_at').eq('space_id',spaceId).order('created_at').limit(200),
   supabase.from('space_object_acl').select('id,object_type,object_id,subject_profile_id,action,effect').eq('space_id',spaceId).limit(500)
  ]).then(results=>{
   if(!active)return;
   if(results.some(r=>r.error)){setFailed(true);return;}
   setItems(results[0].data||[]);setComments(results[1].data||[]);setAcl(results[2].data||[]);
  }).catch(()=>{if(active)setFailed(true);});
  return()=>{active=false;};
 },[spaceId,profileId]);
 function addItem(e){
  e.preventDefault();if(!chosenList)return;
  const form=e.currentTarget,fields=new FormData(form);
  return runAction(async()=>{const {error}=await supabase.from('shared_list_item').insert({id:uuidv7(),space_id:spaceId,list_id:chosenList.id,title:String(fields.get('title')).trim(),quantity:String(fields.get('quantity')||'').trim()||null,created_by_profile_id:profileId});if(error)throw error;form.reset();},'Elemento añadido.');
 }
 function updateItem(item,status){
  return runAction(async()=>{const {data,error}=await supabase.from('shared_list_item').update({status}).eq('space_id',spaceId).eq('id',item.id).select('id');if(error)throw error;if(data?.length!==1)throw Error('Cambio no confirmado.');},'Elemento actualizado.');
 }
 function addComment(e){
  e.preventDefault();if(!chosen)return;
  const form=e.currentTarget,body=String(new FormData(form).get('body')).trim();
  if(!body)return;
  return runAction(async()=>{const {error}=await supabase.from('space_comment').insert({id:uuidv7(),space_id:spaceId,object_type:chosen.type,object_id:chosen.id,body,author_profile_id:profileId});if(error)throw error;form.reset();},'Comentario guardado.');
 }
 function saveAcl(e){
  e.preventDefault();if(!chosen||!peers.some(m=>m.profile_id===subject)||!window.confirm('¿Aplicar este permiso específico al objeto y miembro elegidos?'))return;
  return runAction(async()=>{const {error}=await supabase.rpc('set_space_object_acl',{p_space_id:spaceId,p_object_type:chosen.type,p_object_id:chosen.id,p_subject_profile_id:subject,p_action:action,p_effect:effect});if(error)throw error;},'Permiso actualizado.');
 }
 return <section className="content-card" aria-label="Colaboración del espacio">
  <h2>Colaboración</h2><p>Los datos personales no se copian al espacio. El servidor verifica los permisos de cada operación.</p>
  {failed?<p role="alert">No se pudo consultar la colaboración.</p>:items===null||comments===null||acl===null?<p role="status">Cargando colaboración…</p>:<>
   {chosenList&&<><h3>Elementos de listas</h3><label>Lista colaborativa<select value={chosenList.id} onChange={e=>setListId(e.target.value)}>{lists.map(l=><option key={l.id} value={l.id}>{l.title}</option>)}</select></label>
   {can('create','list_item',null)&&<form className="space-form" onSubmit={addItem}><label>Nuevo elemento<input name="title" required maxLength={240}/></label><label>Cantidad (opcional)<input name="quantity" maxLength={120}/></label><button disabled={busy}>Añadir elemento</button></form>}
   <ul className="space-rows">{items.filter(i=>i.list_id===chosenList.id&&i.status!=='removed').map(i=><li key={i.id}><strong>{i.title}{i.quantity?' · '+i.quantity:''}</strong><span>{i.status==='done'?'Hecho':'Pendiente'}</span>{can('edit','list_item',i.id)&&<button disabled={busy} onClick={()=>updateItem(i,i.status==='done'?'open':'done')}>{i.status==='done'?'Reabrir':'Marcar hecho'}</button>}</li>)}</ul></>}
   {chosen&&<><h3>Comentarios y permisos</h3><label>Objeto colaborativo<select value={chosen.key} onChange={e=>setTarget(e.target.value)}>{targets.map(t=><option key={t.key} value={t.key}>{t.label}</option>)}</select></label>
   <ul className="space-rows">{comments.filter(c=>c.object_type===chosen.type&&c.object_id===chosen.id).map(c=><li key={c.id}><strong>{c.author_profile_id===profileId?'Tú':'Miembro del espacio'}</strong><span>{c.body}</span></li>)}</ul>
   {can('comment',chosen.type,chosen.id)&&<form className="space-form" onSubmit={addComment}><label>Comentario<textarea name="body" required maxLength={2000}/></label><button disabled={busy}>Publicar comentario</button></form>}
   {canManage&&peers.length>0&&<details><summary>Permisos específicos del objeto</summary><p>El permiso explícito reemplaza al rol para este objeto; el propietario conserva su administración.</p><form className="space-form" onSubmit={saveAcl}><label>Miembro<select value={subject} onChange={e=>setSubject(e.target.value)} required><option value="">Seleccionar</option>{peers.map(m=><option key={m.profile_id} value={m.profile_id}>{m.profile_id.slice(-8)} · {m.role}</option>)}</select></label><label>Acción<select value={action} onChange={e=>setAction(e.target.value)}>{actions.map(a=><option key={a} value={a}>{labels[a]}</option>)}</select></label><label>Permiso<select value={effect} onChange={e=>setEffect(e.target.value)}><option value="deny">Denegar</option><option value="allow">Permitir</option></select></label><button disabled={busy}>Aplicar permiso</button></form><ul className="space-rows">{acl.filter(a=>a.object_type===chosen.type&&a.object_id===chosen.id).map(a=><li key={a.id}>{a.subject_profile_id.slice(-8)} · {labels[a.action]||a.action} · {a.effect==='allow'?'Permitido':'Denegado'}</li>)}</ul></details>}</>}
   <small>Se muestran hasta 200 elementos y comentarios y hasta 500 permisos visibles; no es un historial exhaustivo.</small>
  </>}
 </section>;
}
