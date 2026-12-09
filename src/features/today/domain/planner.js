// Read-only provisional planner. No fixed numerical weights or schedule writes.
const visible = (row) => row && !row.deleted_at && !row.archived_at;
const eligible = (task) => visible(task) && ['todo','in_progress'].includes(task.status);
const priorityOf = (task) => Number.isInteger(Number(task.priority)) && task.priority != null && Number(task.priority) >= 1 && Number(task.priority) <= 5 ? Number(task.priority) : 3;
const minutesOf = (task) => Number.isFinite(Number(task.estimated_duration_minutes)) && Number(task.estimated_duration_minutes) > 0 ? Number(task.estimated_duration_minutes) : null;
export function proposeFocus({tasks=[], goals=[], subgoals=[], contributionRelations=[], today, capacityMinutes=null, excludedIds=[]}={}) {
  const activeGoals = new Set(goals.filter(g => visible(g) && g.status === 'active').map(g => g.id));
  const activeSubgoals = new Set(subgoals.filter(g => visible(g) && g.status === 'active' && activeGoals.has(g.goal_id)).map(g => g.id));
  const linked = new Set(contributionRelations.filter(r => r.relation_status === 'confirmed' && (activeGoals.has(r.goal_id) || activeSubgoals.has(r.subgoal_id))).map(r => r.task_id));
  const excluded = new Set(excludedIds);
  const limited = Number.isFinite(capacityMinutes) && capacityMinutes >= 0;
  const candidates = tasks.filter(t => eligible(t) && !excluded.has(t.id)).map(task => ({
    task, priority: priorityOf(task), minutes: minutesOf(task), linked: linked.has(task.id),
    due: task.due_date || null,
  })).sort((a,b) => a.priority-b.priority || Number(b.linked)-Number(a.linked) || (a.due || '9999-12-31').localeCompare(b.due || '9999-12-31') || String(a.task.id).localeCompare(String(b.task.id)));
  let remaining = limited ? capacityMinutes : null;
  const selected = [];
  const deferred = [];
  for (const candidate of candidates) {
    if (limited && (candidate.minutes === null || candidate.minutes > remaining)) {
      deferred.push(candidate.task.id);
      continue;
    }
    if (selected.length >= 3) { deferred.push(candidate.task.id); continue; }
    const reason = ['Prioridad registrada: '+candidate.priority];
    if (candidate.linked) reason.push('Vinculada a una meta activa');
    if (candidate.due) reason.push(candidate.due < today ? 'Fecha límite vencida' : candidate.due === today ? 'Fecha límite hoy' : 'Fecha límite '+candidate.due);
    if (candidate.minutes !== null) reason.push(candidate.minutes+' min estimados');
    else reason.push('Duración no registrada');
    selected.push({...candidate, reason});
    if (limited) remaining -= candidate.minutes;
  }
  return {focus: selected[0] || null, next: selected.slice(1), deferred, remainingMinutes: remaining,
    limitations: ['Disponibilidad de Agenda, compromisos y bloques protegidos aún no comprobados.','Dependencias, contexto y equilibrio no se infieren sin datos.','Orden provisional; no reserva tiempo ni modifica tareas.']};
}
