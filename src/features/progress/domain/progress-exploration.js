// Local evidence-based proposals only. Structural ownership is not a prerequisite.
export function suggestProgressDependencies(nodes,edges,graph,target){
 const parent=graph.byId.get(target);if(!parent||parent.unavailable||parent.satisfied||parent.status==='cancelled')return [];
 const recorded=new Set(edges.filter(e=>e.dependent_node_id===target).map(e=>e.prerequisite_node_id));
 return nodes.filter(n=>n.parent_id===target&&['subgoal','milestone'].includes(n.entity_type)&&!n.unavailable&&!n.satisfied&&n.status!=='cancelled'&&!recorded.has(n.id)&&!graph.wouldCycle(target,n.id)).slice(0,12).map(n=>({dependent_node_id:target,prerequisite_node_id:n.id,rationale:'El elemento «'+n.title+'» pertenece a «'+parent.title+'» y todavía no registra un resultado satisfecho. Esto no demuestra que sea indispensable: confirma solo si debe cumplirse antes de avanzar.',source:n.entity_type==='subgoal'?'Jerarquía meta/submeta':'Hito del proyecto'}));
}
export function layoutProgressRoute(graph,target,limit=32){
 const route=graph.route(target,limit+1);
 if(route.incomplete||route.steps.length>limit)return null;
 const levels=new Map(),columns=new Map(),ids=new Set(route.steps.map(s=>s.id));
 for(const step of route.steps){
  const predecessors=(graph.byDependent.get(step.id)||[]).filter(e=>e.status==='confirmed'&&ids.has(e.prerequisite_node_id));
  const depth=Math.max(0,...predecessors.map(e=>(levels.get(e.prerequisite_node_id)??0)+1));
  levels.set(step.id,depth);if(!columns.has(depth))columns.set(depth,[]);columns.get(depth).push(step);
 }
 const w=240,h=92,positions=new Map();
 for(const [depth,steps] of columns)steps.forEach((step,index)=>positions.set(step.id,{...step,x:16+depth*w,y:16+index*h,depth}));
 const links=[];for(const step of route.steps)for(const edge of graph.byDependent.get(step.id)||[])if(edge.status==='confirmed'&&positions.has(edge.prerequisite_node_id))links.push({id:edge.id,from:positions.get(edge.prerequisite_node_id),to:positions.get(step.id),group:edge.alternative_group||null,state:graph.condition(edge)});
 return {nodes:[...positions.values()],links,width:Math.max(1,columns.size)*w+16,height:Math.max(1,...[...columns.values()].map(c=>c.length))*h+16};
}
