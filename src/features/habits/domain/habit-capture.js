const fold=s=>s.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
const dayNames=['lunes','martes','miercoles','jueves','viernes','sabado','domingo'];
// Only unambiguous, explicit Spanish configuration is inferred. No writes.
export function interpretHabitCapture(input){
 const raw=String(input||'').trim();
 if(!raw)return {proposal:null,message:'Describe el hábito que quieres crear.'};
 const text=fold(raw);
 const match=raw.match(/^(?:quiero|deseo|voy a|hábito:|habito:)\s*(.+)$/i);
 if(!match||/\b(no quiero|no debo|dejar de|evitar|excepto|menos|alternos|cada dos)\b/.test(text))return {proposal:null,message:'Indica el comportamiento positivo y los días concretos; no se ha creado nada.'};
 const rest=match[1];const clean=fold(rest);
 const every=/\b(cada dia|todos los dias|diariamente)\b/.test(clean);
 const workdays=/\b(de lunes a viernes|dias laborables)\b/.test(clean);
 const weekend=/\b(fines de semana|fin de semana)\b/.test(clean);
 const days=dayNames.flatMap((d,i)=>new RegExp('\\b'+d+'\\b').test(clean)?[i+1]:[]);
 const modes=Number(every)+Number(workdays)+Number(weekend);
 if(modes>1||(!every&&!workdays&&!weekend&&days.length===0)||(/\b(?:a|hasta)\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b/.test(clean)&&!workdays))return {proposal:null,message:'¿Qué días quieres practicarlo? Indica una frecuencia explícita, por ejemplo todos los días.'};
 const weekdays=every?[1,2,3,4,5,6,7]:workdays?[1,2,3,4,5]:weekend?[6,7]:days;
 const duration=[...clean.matchAll(/\b(\d{1,4})\s*(minutos?|min|horas?|h)\b/g)];
 const time=clean.match(/\ba las\s+(\d{1,2}):(\d{2})\b/);
 if(duration.length>1)return {proposal:null,message:'Hay más de una duración. Revisa los minutos deseados.'};
 const minutes=duration.length?Number(duration[0][1])*(/^h/.test(duration[0][2])?60:1):null;
 if(minutes!==null&&(minutes<1||minutes>1440))return {proposal:null,message:'Duración fuera de rango.'};
 if(time&&(Number(time[1])>23||Number(time[2])>59))return {proposal:null,message:'Horario fuera de rango.'};
 // Keep the original intent in description; derive a concise editable name from the action.
 const boundary=clean.search(/\b(?:cada dia|todos los dias|diariamente|de lunes a viernes|dias laborables|fines? de semana|los (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)|lunes|martes|miercoles|jueves|viernes|sabado|domingo|a las|\d+\s*(?:minutos?|min|horas?|h)\b)/);
 const name=(boundary>=0?rest.slice(0,boundary):rest).trim().replace(/[,.\s]+$/,'');
 if(!name||name.length>160)return {proposal:null,message:'Especifica un nombre de hábito breve.'};
 return {proposal:{name:name[0].toUpperCase()+name.slice(1),description:raw.slice(0,2000),weekdays,duration_target_minutes:minutes===null?'':String(minutes),preferred_time:time?time[1].padStart(2,'0')+':'+time[2]:''},message:'Borrador interpretado. Revisa la frecuencia y la medición antes de guardarlo.'};
}
