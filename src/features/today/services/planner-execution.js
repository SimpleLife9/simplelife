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
export async function executeTaskTransition(client, task, ownerId, action) {
  if(!ownerId || !task?.updated_at) throw new Error('No se dispone de una versión verificable de la tarea.');
  const patch=executionPatch(task,action);
  const {data,error}=await client.from('task').update(patch).eq('id',task.id).eq('owner_user_id',ownerId).eq('updated_at',task.updated_at).eq('status',task.status).is('archived_at',null).is('deleted_at',null).select('id');
  if(error) throw error;
  if(data?.length!==1) throw new Error('La tarea cambió. Actualiza Hoy antes de volver a intentarlo.');
}
