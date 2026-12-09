// Conservative local interpretation of explicit Spanish availability statements.
// Unrecognized, conflicting and commitment-changing requests never mutate anything.
export function interpretDayChange(input){
 const text=String(input||'').trim().normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
 if(!text)return {kind:'clarify',message:'Describe qué cambió en tu día.'};
 if(/\b(cancelar|cancela|mover|mueve|cambiar|cambia|aplazar|aplaza|reprogramar|reprograma)\b.{0,45}\b(cita|reunion|compromiso|evento|bloque|reserva)\b/.test(text))return {kind:'authorization',message:'Revisa ese compromiso en Agenda. No se cambiará sin autorización.'};
 if(/\b(no|sin)\s+(quiero|necesito|puedo)\s+descansar\b/.test(text))return {kind:'clarify',message:'¿Qué disponibilidad tienes realmente?'};
 if(/\b(necesito|quiero|voy a)\s+(descansar|dormir|tomar un descanso)\b/.test(text))return {kind:'rest',minutes:0,message:'Propuesta de descanso; no cambia compromisos ni tareas.'};
 if(/\b(no tengo tiempo|no puedo hacer nada|hoy no tengo tiempo)\b/.test(text))return {kind:'capacity',minutes:0,message:'Disponibilidad declarada: 0 minutos.'};
 if(/\b(no|sin|menos|mas)\b.{0,14}\b\d+\s*(h|horas?|minutos?|min)\b/.test(text))return {kind:'clarify',message:'Indica el tiempo total disponible, no una diferencia o una negación.'};
 const duration=/\b(\d{1,4})\s*(horas?|h|minutos?|min)\b/g;
 const matches=[...text.matchAll(duration)];
 const explicit=/\b(tengo|dispongo de|me quedan|puedo dedicar|cuento con|disponibilidad de|solo puedo)\b/.test(text);
 if(explicit&&matches.length===1){
   const minutes=Number(matches[0][1])*(/^(h|hora)/.test(matches[0][2])?60:1);
   if(minutes>=0&&minutes<=1440)return {kind:'capacity',minutes,message:'Disponibilidad declarada: '+minutes+' minutos. Revisa la propuesta antes de guardar.'};
 }
 return {kind:'clarify',message:'¿Cuántos minutos puedes dedicar ahora, o qué tarea quieres priorizar? No he cambiado nada.'};
}
export function suggestCapacityPattern(decisions){
 const latest=new Map(),accepted=new Map();
 for(const row of decisions||[]){
   if(!row||!row.plan_date||!Number.isInteger(row.revision))continue;
   if(!latest.has(row.plan_date)||latest.get(row.plan_date).revision<row.revision)latest.set(row.plan_date,row);
   if(row.decision==='accepted'&&(!accepted.has(row.plan_date)||accepted.get(row.plan_date).revision<row.revision))accepted.set(row.plan_date,row);
 }
 const observed=[...accepted.values()].filter(row=>latest.get(row.plan_date)?.decision!=='rejected'&&Number.isInteger(row.capacity_minutes)&&row.capacity_minutes>0).sort((a,b)=>b.plan_date.localeCompare(a.plan_date)).slice(0,7);
 if(observed.length<5)return null;
 const minutes=observed.map(x=>x.capacity_minutes).sort((a,b)=>a-b);
 const median=minutes[Math.floor(minutes.length/2)];
 if(minutes[minutes.length-1]-minutes[0]>Math.max(15,median*0.25))return null;
 return {minutes:median,sampleDays:observed.length,message:'Hipótesis basada en disponibilidad declarada en '+observed.length+' días. No es una preferencia confirmada.'};
}
