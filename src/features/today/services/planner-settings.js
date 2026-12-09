export async function loadPlannerSettings(client,ownerId){
 const {data,error}=await client.from('planner_day_setting').select('owner_user_id,close_time,auto_replan,preferred_capacity_minutes,dismissed_capacity_minutes').eq('owner_user_id',ownerId).maybeSingle();
 if(error)throw error;
 return data||{owner_user_id:ownerId,close_time:null,auto_replan:false};
}
export async function savePlannerSettings(client,ownerId,{closeTime=null,autoReplan=false}={}){
 if(!ownerId||typeof autoReplan!=='boolean'||(closeTime!==null&&!/^([01]\d|2[0-3]):[0-5]\d$/.test(closeTime)))throw new Error('Configuración de planificación inválida.');
 const payload={close_time:closeTime,auto_replan:autoReplan};
 // Update existing row first, otherwise insert; avoid an upsert requiring owner-column UPDATE privileges.
 const update=await client.from('planner_day_setting').update(payload).eq('owner_user_id',ownerId).select('owner_user_id');
 if(update.error)throw update.error;
 if(update.data?.length===1)return;
 const insert=await client.from('planner_day_setting').insert({owner_user_id:ownerId,...payload}).select('owner_user_id').single();
 if(insert.error)throw insert.error;
 if(insert.data?.owner_user_id!==ownerId)throw new Error('No se confirmó la configuración.');
}
export async function loadPlannerSummaries(client,ownerId){
 const {data,error}=await client.from('planner_day_summary').select('*').eq('owner_user_id',ownerId).order('plan_date',{ascending:false}).limit(14);
 if(error)throw error;
 return Array.isArray(data)?data:[];
}

export async function saveCapacityPreference(client,ownerId,minutes,accept){
 if(!ownerId||!Number.isInteger(minutes)||minutes<0||minutes>1440||typeof accept!=='boolean')throw new Error('Preferencia inválida.');
 const payload=accept?{preferred_capacity_minutes:minutes,dismissed_capacity_minutes:null}:{dismissed_capacity_minutes:minutes};
 const update=await client.from('planner_day_setting').update(payload).eq('owner_user_id',ownerId).select('owner_user_id');
 if(update.error)throw update.error;
 if(update.data?.length===1)return;
 const insert=await client.from('planner_day_setting').insert({owner_user_id:ownerId,...payload}).select('owner_user_id').single();
 if(insert.error)throw insert.error;
 if(insert.data?.owner_user_id!==ownerId)throw new Error('No se confirmó la preferencia.');
}
export async function clearCapacityPreference(client,ownerId){
 const r=await client.from('planner_day_setting').update({preferred_capacity_minutes:null,dismissed_capacity_minutes:null}).eq('owner_user_id',ownerId).select('owner_user_id');
 if(r.error)throw r.error;if(r.data?.length!==1)throw new Error('Preferencia no disponible.');
}
