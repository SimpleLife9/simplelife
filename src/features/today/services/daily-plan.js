import {uuidv7} from '../../../lib/uuidv7.js';
const fields='id,owner_user_id,plan_date,revision,decision,focus_task_id,next_task_id,later_task_id,capacity_minutes,created_at';
export async function loadDailyPlan(client,ownerId,day){
 if(!ownerId || !/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new Error('Falta identidad o fecha del plan.');
 const {data,error}=await client.from('daily_plan_decision').select(fields).eq('owner_user_id',ownerId).eq('plan_date',day).order('revision',{ascending:false}).limit(1).maybeSingle();
 if(error) throw error;return data || null;
}
export function dailyPlanIntent({ownerId,day,previous=null,decision,taskIds=[],capacity=null,id=uuidv7()}){
 if(!ownerId || !/^\d{4}-\d{2}-\d{2}$/.test(day) || !['accepted','rejected','rest','closed'].includes(decision)) throw new Error('Decisión de plan inválida.');
 if(previous && (previous.owner_user_id!==ownerId || previous.plan_date!==day || !Number.isInteger(previous.revision))) throw new Error('Versión de plan inválida.');
 if(taskIds.length>3 || taskIds.some(x=>typeof x!=='string'||!x) || new Set(taskIds).size!==taskIds.length || (decision==='accepted'&&!taskIds.length) || (['rest','closed'].includes(decision)&&taskIds.length)) throw new Error('Selección de tareas inválida.');
 if(capacity!==null && (!Number.isInteger(capacity)||capacity<0||capacity>1440)) throw new Error('Duración de plan inválida.');
 return {id,owner_user_id:ownerId,plan_date:day,revision:(previous?.revision || 0)+1,decision,focus_task_id:taskIds[0]||null,next_task_id:taskIds[1]||null,later_task_id:taskIds[2]||null,capacity_minutes:capacity};
}
export async function appendDailyPlan(client,intent){
 const result=await client.from('daily_plan_decision').insert(intent).select(fields).single();
 if(!result.error && result.data) return result.data;
 // Reconcile a retry of the exact same operation; do not overwrite another revision.
 const {data:existing,error}=await client.from('daily_plan_decision').select(fields).eq('id',intent.id).eq('owner_user_id',intent.owner_user_id).maybeSingle();
 if(!error && existing && Object.entries(intent).every(([key,value])=>existing[key]===value)) return existing;
 if(result.error?.code==='23505') throw new Error('El plan cambió en otra sesión. Actualiza Hoy antes de guardar.');
 throw result.error || new Error('No se pudo confirmar el plan.');
}
