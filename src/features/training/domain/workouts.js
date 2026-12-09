export function latestSets(rows,exerciseInstanceId){
 const map=new Map();for(const row of rows){if(row.session_exercise_id!==exerciseInstanceId)continue;const old=map.get(row.set_number);if(!old||old.revision<row.revision)map.set(row.set_number,row);}
 return [...map.values()].sort((a,b)=>a.set_number-b.set_number);
}
export function loadKg(row){
 if(row.status!=='recorded'||row.load_kind!=='external'||row.load_value==null||!['kg','lb'].includes(row.load_unit))return null;
 const n=Number(row.load_value);return Number.isFinite(n)&&n>=0?n*(row.load_unit==='lb'?0.45359237:1):null;
}
export function sessionMetrics(sets){
 const rows=sets.filter(x=>x.status==='recorded');
 const weighted=rows.map(row=>({row,kg:loadKg(row)})).filter(x=>x.kg!==null);
 const volume=weighted.reduce((n,x)=>n+x.kg*x.row.reps,0);
 return {sets:rows.length,reps:rows.reduce((n,x)=>n+x.reps,0),volumeKg:weighted.length?volume:null,maxKg:weighted.length?Math.max(...weighted.map(x=>x.kg)):null,weightedSets:weighted.length,unmeasuredSets:rows.length-weighted.length};
}
export function exerciseHistory(exerciseId,sessions,instances,logs){
 const completed=new Map(sessions.filter(x=>x.status==='completed').map(x=>[x.id,x]));
 const grouped=new Map();
 for(const item of instances.filter(x=>x.exercise_id===exerciseId&&completed.has(x.session_id))){
 const rows=grouped.get(item.session_id)||[];rows.push(...latestSets(logs,item.id));grouped.set(item.session_id,rows);
 }
 return [...grouped].map(([id,rows])=>({session:completed.get(id),...sessionMetrics(rows)})).sort((a,b)=>b.session.session_date.localeCompare(a.session.session_date)||String(b.session.finished_at).localeCompare(String(a.session.finished_at)));
}
export const displayKg=n=>n===null?'Sin datos':new Intl.NumberFormat('es',{maximumFractionDigits:2}).format(n)+' kg';
