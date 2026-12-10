export const destinationFields={goal:'goal_id',subgoal:'subgoal_id',project:'project_id',milestone:'project_milestone_id',criterion:'success_criterion_id'};
export function destinationPayload(kind,id){const key=destinationFields[kind];if(!key||!id)throw Error('Destino no válido.');return {[key]:id};}
export function latestObservations(rows){
 const byPeriod=new Map();for(const x of rows){const key=JSON.stringify([x.indicator_definition_id,x.period_start,x.period_end]);if(!byPeriod.has(key)||byPeriod.get(key).revision<x.revision)byPeriod.set(key,x);}
 return [...byPeriod.values()].sort((a,b)=>a.period_start.localeCompare(b.period_start)||a.period_end.localeCompare(b.period_end));
}
export function evidenceForTarget(target,criteria,relations,evidence){
 const allowed=new Set(criteria.filter(c=>c.target_node_id===target&&c.status==='active').map(c=>c.id));
 const ids=new Set(relations.filter(r=>r.status==='confirmed'&&(r.target_node_id===target||allowed.has(r.success_criterion_id))).map(r=>r.evidence_id));
 return evidence.filter(e=>ids.has(e.id)&&e.status==='active');
}
