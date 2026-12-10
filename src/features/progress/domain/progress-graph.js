export const kinds={goal:'Meta',subgoal:'Submeta',project:'Proyecto',milestone:'Hito',task:'Tarea'};
export const edgeLabels={suggested:'Sugerida',confirmed:'Confirmada',rejected:'Rechazada',withdrawn:'Retirada'};
export function buildProgressGraph(nodes,dependencies,manualRequirements=[]){
 const byId=new Map(nodes.map(n=>[n.id,n]));
 const byDependent=new Map(),byPrerequisite=new Map();
 for(const e of dependencies){
  if(!['confirmed','suggested'].includes(e.status))continue;
  if(!byDependent.has(e.dependent_node_id))byDependent.set(e.dependent_node_id,[]);
  if(!byPrerequisite.has(e.prerequisite_node_id))byPrerequisite.set(e.prerequisite_node_id,[]);
  byDependent.get(e.dependent_node_id).push(e);byPrerequisite.get(e.prerequisite_node_id).push(e);
 }
 const condition=e=>{
  if(e.status==='suggested')return 'suggested';
  const node=byId.get(e.prerequisite_node_id);
  if(!node||node.unavailable||node.status==='cancelled'||node.satisfied==null)return 'review';
  return node.satisfied?'satisfied':'pending';
 };
 const manualByNode=new Map();
 for(const r of manualRequirements){if(r.prerequisite_node_id!=null||!['suggested','confirmed'].includes(r.status))continue;if(!manualByNode.has(r.dependent_node_id))manualByNode.set(r.dependent_node_id,[]);manualByNode.get(r.dependent_node_id).push(r);}
 const state=id=>{
  const node=byId.get(id);const requirements=(byDependent.get(id)||[]).map(edge=>({edge,node:byId.get(edge.prerequisite_node_id)||null,state:condition(edge)}));
  requirements.push(...(manualByNode.get(id)||[]).map(edge=>({edge,node:null,manual:true,state:edge.condition_state||'review'})));
  const buckets=new Map();for(const r of requirements.filter(x=>x.state!=='suggested')){const key=r.edge.alternative_group?'group:'+r.edge.alternative_group:(r.manual?'condition:':'id:')+r.edge.id;if(!buckets.has(key))buckets.set(key,[]);buckets.get(key).push(r);}
  const groups=[...buckets].map(([key,members])=>({key,members,state:members.some(x=>x.state==='satisfied')?'satisfied':members.some(x=>x.state==='review')?'review':'pending'}));
  const blocked=groups.filter(x=>x.state==='pending').flatMap(x=>x.members),review=groups.filter(x=>x.state==='review').flatMap(x=>x.members),suggestions=requirements.filter(x=>x.state==='suggested');
  const status=!node||node.unavailable||node.status==='cancelled'?'unavailable':node.satisfied?'completed':blocked.length?'blocked':review.length?'review':suggestions.length?'recommended':'ready';
  return {status,requirements,groups,blocked,review,suggestions};
 };
 const route=(target,limit=300)=>{
  const result=[],seen=new Set(),visiting=new Set();let incomplete=false;
  const walk=(id,depth)=>{
   if(visiting.has(id)){incomplete=true;return;}
   if(seen.has(id))return;
   if(depth>100||seen.size>=limit){incomplete=true;return;}
   seen.add(id);visiting.add(id);
   for(const edge of byDependent.get(id)||[])if(edge.status==='confirmed')walk(edge.prerequisite_node_id,depth+1);
   visiting.delete(id);result.push({id,node:byId.get(id)||null,...state(id)});
  };
  walk(target,0);return {steps:result,incomplete};
 };
 const wouldCycle=(dependent,prerequisite)=>{
  const stack=[prerequisite],seen=new Set();
  while(stack.length){const id=stack.pop();if(id===dependent)return true;if(seen.has(id))continue;seen.add(id);for(const edge of byDependent.get(id)||[])stack.push(edge.prerequisite_node_id);}
  return false;
 };
 return {byId,byDependent,byPrerequisite,condition,state,route,wouldCycle};
}
