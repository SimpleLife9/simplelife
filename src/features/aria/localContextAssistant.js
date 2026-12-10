const normalize=value=>String(value??'').normalize('NFD').replace(/\p{Diacritic}/gu,'').toLocaleLowerCase('es').replace(/[¿?¡!.,;:]/g,' ').replace(/\s+/g,' ').trim();
// A bounded, deterministic local assistant. It is not a language model.
export function answerContext(question,label,titles){
 const q=normalize(question);
 if(!q||q.length>200||!Array.isArray(titles)||titles.length>20)return null;
 if(!/^(cuantos|cuantas|cuanto|cuanta|que|cuales|muestra|lista|ver|ensename|dime)\b/.test(q))return null;
 if(/\b(crea|crear|borra|elimina|cambia|modifica|envia|comparte|transfiere|paga|compra|completa|marca|archiva|prioriza|ordena)\b/.test(q))return null;
 const words=new Set('cuantos cuantas cuanto cuanta que cuales muestra lista ver ensename dime tengo tienes hay son el la los las un una de del mi mis este esta estos estas en visibles visible registro registros total numero tarea tareas objetivo objetivos meta metas area areas proyecto proyectos habito habitos pendiente pendientes activo activa activos activas'.split(' '));
 if(q.split(' ').some(word=>!words.has(word)))return null;
 const count=/\b(cuantos|cuantas|cuanto|cuanta|total|numero)\b/.test(q);
 const list=/\b(que|cuales|muestra|lista|ver|ensename|dime)\b/.test(q);
 if(!count&&!list)return null;
 // Do not answer questions about different scopes or unknown attributes.
 if(/\b(fecha|fechas|vencen|vencimiento|urgente|urgentes|prioridad|prioridades|bloqueada|bloqueadas|bloqueado|bloqueados|dinero|coste|costo|ayer|hoy|manana|semana|compartidas|compartidos|otra|otro|otras|otros)\b/.test(q))return null;
 const scope=normalize(label);
 for(const [word,group] of [['tarea','tarea'],['tareas','tarea'],['objetivo','objetivo'],['objetivos','objetivo'],['meta','objetivo'],['metas','objetivo'],['area','area'],['areas','area'],['proyecto','proyecto'],['proyectos','proyecto'],['habito','habito'],['habitos','habito']]){
  if(q.split(' ').includes(word)&&!scope.includes(group))return null;
 }
 const summary=titles.length===20?label+': se muestran 20 registros; puede haber más.':label+': '+titles.length+(titles.length===1?' registro visible.':' registros visibles.');
 return {summary,titles:count?[]:titles.map(value=>String(value??'')).filter(Boolean)};
}
