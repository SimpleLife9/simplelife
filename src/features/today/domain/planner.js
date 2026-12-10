// Read-only provisional planner. No fixed numerical weights or schedule writes.
const visible = (row) => row && !row.deleted_at && !row.archived_at;
const eligible = (task) => visible(task) && ['todo','in_progress'].includes(task.status);
const priorityOf = (task) => Number.isInteger(Number(task.priority)) && task.priority != null && Number(task.priority) >= 1 && Number(task.priority) <= 5 ? Number(task.priority) : 3;
const minutesOf = (task) => Number.isFinite(Number(task.estimated_duration_minutes)) && Number(task.estimated_duration_minutes) > 0 ? Number(task.estimated_duration_minutes) : null;
export function proposeFocus({tasks=[], goals=[], subgoals=[], contributionRelations=[], today, capacityMinutes=null, excludedIds=[], projects=[], taskProjectLinks=[], schedules=[], now=Date.now(), preferredAreaId=null, agendaEvidence=null, declaredContext=null, dependencyStates=null}={}) {
  const activeGoals = new Set(goals.filter(g => visible(g) && g.status === 'active').map(g => g.id));
  const activeSubgoals = new Set(subgoals.filter(g => visible(g) && g.status === 'active' && activeGoals.has(g.goal_id)).map(g => g.id));
  const linked = new Set(contributionRelations.filter(r => r.relation_status === 'confirmed' && (activeGoals.has(r.goal_id) || activeSubgoals.has(r.subgoal_id))).map(r => r.task_id));
  const activeGoalRows=new Map(goals.filter(g=>activeGoals.has(g.id)).map(g=>[g.id,g]));
  const subgoalParents=new Map(subgoals.filter(g=>activeSubgoals.has(g.id)).map(g=>[g.id,g.goal_id]));
  const activeProjects=new Set(projects.filter(p=>visible(p)&&['planning','active'].includes(p.status)).map(p=>p.id));
  const linksForTask=new Map();
  for(const link of taskProjectLinks.filter(l=>activeProjects.has(l.project_id))){
    if(!linksForTask.has(link.task_id))linksForTask.set(link.task_id,new Set());
    linksForTask.get(link.task_id).add(link.project_id);
  }
  const goalForRelation=r=>activeGoalRows.get(r.goal_id||subgoalParents.get(r.subgoal_id));
  const evidenceFor=task=>{
    const projectIds=linksForTask.get(task.id)||new Set();
    const goalRows=contributionRelations.filter(r=>r.relation_status==='confirmed'&&(r.task_id===task.id||projectIds.has(r.project_id))).map(goalForRelation).filter(Boolean);
    const areaMatch=Boolean(preferredAreaId&&goalRows.some(g=>g.life_area_id===preferredAreaId));
    const reservation=schedules.filter(s=>s.task_id===task.id&&s.schedule_status==='confirmed'&&Date.parse(s.ends_at)>now&&Date.parse(s.starts_at)<=now).sort((a,b)=>Date.parse(a.starts_at)-Date.parse(b.starts_at))[0];
    return {linked:linked.has(task.id)||goalRows.length>0,projectLinked:projectIds.size>0,areaMatch,reservation};
  };
  const excluded = new Set(excludedIds);
  const limited = Number.isFinite(capacityMinutes) && capacityMinutes >= 0;
  const dependencyDeferred=tasks.filter(t=>eligible(t)&&!excluded.has(t.id)&&dependencyStates&&['blocked','review','unavailable'].includes(dependencyStates[t.id]?.status)).map(t=>t.id);
  const dependencyBlocked=new Set(dependencyDeferred);
  const candidates = tasks.filter(t => eligible(t) && !excluded.has(t.id)&&!dependencyBlocked.has(t.id)).map(task => ({
    task, priority: priorityOf(task), minutes: minutesOf(task), ...evidenceFor(task),
    due: task.due_date || null,
  })).sort((a,b) => Number(Boolean(b.reservation))-Number(Boolean(a.reservation)) || a.priority-b.priority || Number(b.linked)-Number(a.linked) || Number(b.areaMatch)-Number(a.areaMatch) || Number(b.projectLinked)-Number(a.projectLinked) || (a.due || '9999-12-31').localeCompare(b.due || '9999-12-31') || String(a.task.id).localeCompare(String(b.task.id)));
  let remaining = limited ? capacityMinutes : null;
  const selected = [];
  const deferred = [...dependencyDeferred];
  for (const candidate of candidates) {
    if (limited && (candidate.minutes === null || candidate.minutes > remaining)) {
      deferred.push(candidate.task.id);
      continue;
    }
    if (selected.length >= 3) { deferred.push(candidate.task.id); continue; }
    const reason = ['Prioridad registrada: '+candidate.priority];
    if (candidate.reservation) reason.push('Reserva confirmada en curso');
    if (candidate.linked) reason.push('Vinculada a una meta activa');
    if (candidate.projectLinked) reason.push('Proyecto activo vinculado');
    if (candidate.areaMatch) reason.push('Área elegida por ti');
    if (candidate.due) reason.push(candidate.due < today ? 'Fecha límite vencida' : candidate.due === today ? 'Fecha límite hoy' : 'Fecha límite '+candidate.due);
    if (candidate.minutes !== null) reason.push(candidate.minutes+' min estimados');
    else reason.push('Duración no registrada');
    const criteria={
      compromisos:candidate.reservation?'Reserva confirmada en curso':agendaEvidence?.occupied?'Hay un compromiso o bloque ocupado ahora; propuesta para cuando estés libre.':agendaEvidence?.unresolved?'Agenda no certificada; no se supone tiempo libre.':'Sin reserva confirmada en curso para esta tarea.',
      impacto:candidate.linked?'Contribución confirmada a una meta activa.':candidate.projectLinked?'Vínculo con proyecto activo; impacto final no demostrado.':'Sin relación activa confirmada.',
      dependencias:dependencyStates?.[candidate.task.id]?.status==='recommended'?'Hay sugerencias sin confirmar; no bloquean la tarea.':dependencyStates?.[candidate.task.id]?'Requisitos confirmados satisfechos o inexistentes.':'No se han verificado requisitos; no se infieren prerrequisitos no registrados.',
      tiempo:reason.filter(x=>/Fecha límite|min estimados|Duración/.test(x)).join(' · ')+(limited?' · capacidad declarada '+capacityMinutes+' min':' · capacidad no declarada'),
      contexto:declaredContext||'No se han declarado recursos o circunstancias adicionales.',
      equilibrio:candidate.areaMatch?'Área elegida explícitamente.':'Sin cuota artificial por áreas; tiempo protegido se conserva.'
    };
    selected.push({...candidate, reason,criteria});
    if (limited) remaining -= candidate.minutes;
  }
  return {focus: selected[0] || null, next: selected.slice(1), deferred, remainingMinutes: remaining,
    limitations: [agendaEvidence?.unresolved||!agendaEvidence?'Disponibilidad de Agenda no certificada.':'Agenda consultada; la propuesta no constituye una reserva.',dependencyStates?'Dependencias confirmadas consultadas; las sugeridas no bloquean. No se infiere contexto ni equilibrio sin datos.':'Dependencias, contexto y equilibrio no se infieren sin datos.','Orden lexicográfico sin pesos numéricos universales; puede corregirse. No se modifican tareas.']};
}
