import {uuidv7} from '../../../lib/uuidv7.js';
// Existing owner-scoped task writer; never mutates Agenda reservations.
const transitions = Object.freeze({
  start: {from:['todo'], status:'in_progress', outcome:null},
  pause: {from:['in_progress'], status:'todo', outcome:null},
  complete: {from:['todo','in_progress'], status:'completed', outcome:'complete'},
  partial: {from:['in_progress'], status:'todo', outcome:'partial_progress'},
  block: {from:['todo','in_progress'], status:'blocked', outcome:'blocked'},
  cancel: {from:['todo','in_progress'], status:'cancelled', outcome:'no_longer_applicable'},
});
export function executionPatch(task, action, now = new Date().toISOString()) {
  const t=transitions[action];
  if (!t || !task?.id || task.archived_at || task.deleted_at || !t.from.includes(task.status)) throw new Error('Transición de tarea no permitida.');
  return {status:t.status, completion_outcome:action === 'start' || action === 'pause' ? task.completion_outcome ?? null : t.outcome, completed_at:action==='complete'?now:null};
}
export function executionIntent(task,ownerId,action,note=null,id=uuidv7()){
 if(!ownerId||!task?.updated_at||task.owner_user_id!==ownerId)throw new Error('No se dispone de una versión verificable de la tarea.');
 executionPatch(task,action);
 const clean=String(note||'').trim();
 if(clean.length>1000)throw new Error('El resultado supera 1000 caracteres.');
 return {p_event_id:id,p_task_id:task.id,p_expected_updated_at:task.updated_at,p_action:action,p_note:clean||null};
}
export async function executeTaskTransition(client,task,ownerId,action,note=null,intent=null){
 const request=intent||executionIntent(task,ownerId,action,note);
 if(request.p_task_id!==task.id||request.p_action!==action||task.owner_user_id!==ownerId)throw new Error('Intención de ejecución no válida.');
 const {data,error}=await client.rpc('record_planner_execution',request);
 if(error)throw new Error(error.code==='40001'?'La tarea cambió. Actualiza Hoy antes de volver a intentarlo.':error.message||'No se pudo registrar el resultado.');
 if(data!==request.p_event_id)throw new Error('No se recibió un comprobante de ejecución.');
 return data;
}
