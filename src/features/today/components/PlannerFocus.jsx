import { useMemo, useState } from 'react';
import { proposeFocus } from '../domain/planner.js';

export function PlannerFocus({tasks, goals, subgoals, contributionRelations, today}) {
  const [capacity, setCapacity] = useState(null);
  const [draft, setDraft] = useState('');
  const [excludedIds, setExcludedIds] = useState([]);
  const proposal = useMemo(() => proposeFocus({tasks, goals, subgoals, contributionRelations, today, capacityMinutes:capacity, excludedIds}), [tasks, goals, subgoals, contributionRelations, today, capacity, excludedIds]);
  const validDraft = draft === '' || (/^\d+$/.test(draft) && Number(draft) <= 1440);
  return <section className="today-insight-card" aria-label="Propuesta de enfoque" style={{marginBottom:'1rem'}}>
    <div className="today-insight-heading"><div><span className="insight-kicker">PLANIFICADOR · PROPUESTA</span><h2>Una prioridad, dos siguientes</h2></div></div>
    <p className="muted">Lista orientativa: no confirma disponibilidad ni reserva tiempo en Agenda.</p>
    {proposal.focus ? <>
      <p><strong>Prioridad propuesta: {proposal.focus.task.action}</strong></p>
      <p>{proposal.focus.reason.join(' · ')}</p>
      <button type="button" className="text-button" onClick={() => setExcludedIds(ids => [...ids, proposal.focus.task.id])}>Proponer otra acción</button>
      {proposal.next.length > 0 && <ol aria-label="Siguientes propuestas">{proposal.next.map(item => <li key={item.task.id}>{item.task.action} — {item.reason.join(' · ')}</li>)}</ol>}
    </> : <p>No hay una tarea elegible con el contexto indicado.</p>}
    <details>
      <summary>Mi día cambió</summary>
      <form onSubmit={event => {event.preventDefault(); if(validDraft) {setCapacity(draft === '' ? null : Number(draft));setExcludedIds([]);}}}>
        <label>Minutos que puedes dedicar (opcional) <input type="number" min="0" max="1440" step="1" value={draft} onChange={event => setDraft(event.target.value)} /></label>
        <button type="submit" className="button" disabled={!validDraft}>Recalcular propuesta</button>
      </form>
      <p className="muted">Las tareas sin duración quedan fuera del cálculo cuando indicas tiempo disponible. No se modifica ninguna tarea.</p>
    </details>
    {capacity !== null && <p>Tiempo declarado: {capacity} min · sin asignar: {proposal.remainingMinutes} min</p>}
    {(capacity !== null || excludedIds.length > 0) && <button type="button" className="text-button" onClick={() => {setCapacity(null);setDraft('');setExcludedIds([]);}}>Restablecer propuesta</button>}
    <details><summary>Cómo se ha calculado</summary><ul>{proposal.limitations.map(text => <li key={text}>{text}</li>)}</ul></details>
  </section>;
}
