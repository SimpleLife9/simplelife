import {uuidv7} from '../../../lib/uuidv7.js';
export async function saveHabit(client,ownerId,values,original=null){
 if(!ownerId||!values.name?.trim()||!values.weekdays?.length)throw new Error('Nombre y días previstos son necesarios.');
 const payload={...values,name:values.name.trim()};
 const result=original?await client.from('habit').update(payload).eq('id',original.id).eq('owner_user_id',ownerId).eq('version',original.version).select('id'):await client.from('habit').insert({id:uuidv7(),owner_user_id:ownerId,...payload}).select('id');
 if(result.error)throw result.error;if(result.data?.length!==1)throw new Error('El hábito cambió o no está disponible.');
}
export async function appendHabitLog(client,ownerId,habitId,day,previous,values){
 const payload={id:uuidv7(),owner_user_id:ownerId,habit_id:habitId,day,revision:(previous?.revision||0)+1,...values};
 const result=await client.from('habit_log').insert(payload).select('id');
 if(result.error)throw result.error;if(result.data?.length!==1)throw new Error('No se confirmó la realización.');
}
