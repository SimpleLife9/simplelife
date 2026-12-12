import { useRef, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { TaskReview } from './TaskReview.jsx';
import { CanonicalAriaPanel } from './CanonicalAriaPanel.jsx';
import { AriaDevContext } from './AriaDevContext.jsx';
import { LocalContextAssistant } from './LocalContextAssistant.jsx';

const sources = {
  tasks: {
    kind: 'task',
    label: 'Tareas pendientes',
    read: (client, owner) => client.from('task').select('id,action').eq('owner_user_id', owner)
      .is('archived_at', null).is('deleted_at', null).in('status', ['todo', 'in_progress', 'blocked']).limit(20),
    title: (row) => row.action,
  },
  goals: {
    kind: 'goal',
    label: 'Objetivos activos',
    read: (client, owner) => client.from('goal').select('id,title').eq('owner_user_id', owner)
      .eq('status', 'active').is('archived_at', null).is('deleted_at', null).limit(20),
    title: (row) => row.title,
  },
  areas: {
    kind: 'area',
    label: 'Áreas de mi vida',
    read: (client, owner) => client.from('life_area').select('id,title').eq('owner_user_id', owner)
      .is('archived_at', null).is('deleted_at', null).order('position').order('id').limit(20),
    title: (row) => row.title,
  },
  projects: {
    kind: 'project',
    label: 'Mis proyectos',
    read: (client, owner) => client.from('project').select('id,name').eq('owner_user_id', owner)
      .is('archived_at', null).is('deleted_at', null).order('name').order('id').limit(20),
    title: (row) => row.name,
  },
  habits: {
    kind: 'habit',
    label: 'Mis hábitos activos',
    read: (client, owner) => client.from('habit').select('id,name').eq('owner_user_id', owner)
      .eq('status', 'active').order('name').order('id').limit(20),
    title: (row) => row.name,
  },
};

export function AriaContextPage({ profile, onOpen }) {
  const [scope, setScope] = useState(null);
  const [rows, setRows] = useState(null);
  const [error, setError] = useState(false);
  const revision = useRef(0);

  async function read(key) {
    const request = ++revision.current;
    setScope(key);
    setRows(null);
    setError(false);
    try {
      const result = await sources[key].read(supabase, profile.id);
      if (request !== revision.current) return;
      if (result.error) throw result.error;
      setRows(result.data ?? []);
    } catch {
      if (request === revision.current) setError(true);
    }
  }

  function clear() {
    revision.current++;
    setScope(null);
    setRows(null);
    setError(false);
  }

  return <section className="content-card">
    <div className="section-title"><h2>Contexto para ARIA</h2><span>Consulta local</span></div>
    <p>Elige los datos de tu cuenta que quieres consultar. Este panel no envía datos a un proveedor de IA.</p>
    <div className="space-form">
      {Object.entries(sources).map(([key, source]) =>
        <button className="button button-secondary" key={key} type="button" onClick={() => read(key)}>{source.label}</button>)}
      {scope && <button className="button button-secondary" type="button" onClick={clear}>Ocultar consulta</button>}
    </div>
    {scope && <section aria-label={sources[scope].label}>
      {error ? <p role="alert">No se pudo cargar esta consulta.</p> : rows === null ? <p role="status">Consultando…</p> :
        rows.length === 0 ? <p>No hay registros en esta consulta.</p> :
          <ul className="space-rows">{rows.map((row) => <li key={row.id}>
            <button type="button" className="text-button" onClick={() => onOpen({
              kind: sources[scope].kind, record_id: row.id, title: sources[scope].title(row),
            })}>{sources[scope].title(row)}</button>
          </li>)}</ul>}
    </section>}
    {scope && rows !== null && !error && <LocalContextAssistant key={'local:'+profile.id+':'+scope} label={sources[scope].label} titles={rows.map(sources[scope].title)} />}
    {scope && <AriaDevContext key={profile.id+':'+scope} scope={scope} />}
    <CanonicalAriaPanel profile={profile} scope={scope} />
    <TaskReview key={profile.id} owner={profile.id} />
  </section>;
}
