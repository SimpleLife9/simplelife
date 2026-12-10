import { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';

export function SpaceCalendar({ spaceId, profileId, refreshKey, runAction, busy }) {
  const [entries, setEntries] = useState(null);
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    let active = true;
    setEntries(null);
    setFailed(false);
    Promise.all([
      supabase.from('space_commitment').select('id,title,starts_at').eq('space_id', spaceId).order('starts_at').limit(100),
      supabase.from('space_busy_window').select('id,profile_id,starts_at,ends_at').eq('space_id', spaceId)
        .gte('ends_at', new Date().toISOString()).order('starts_at').limit(100),
    ]).then(([commitments, blocks]) => {
      if (!active) return;
      if (commitments.error || blocks.error) { setFailed(true); return; }
      setEntries([...commitments.data, ...blocks.data].sort((a, b) => Date.parse(a.starts_at) - Date.parse(b.starts_at)));
    }).catch(() => { if (active) setFailed(true); });
    return () => { active = false; };
  }, [spaceId, refreshKey]);

  function publish(event) {
    event.preventDefault();
    const form = event.currentTarget;
    const fields = new FormData(form);
    return runAction(async () => {
      const start = new Date(fields.get('start'));
      const end = new Date(fields.get('end'));
      if (!(end > start)) throw new Error('El fin debe ser posterior al inicio.');
      const { error } = await supabase.from('space_busy_window').insert({
        id: uuidv7(), space_id: spaceId, profile_id: profileId, starts_at: start.toISOString(), ends_at: end.toISOString(),
      });
      if (error && error.code !== '23505') throw error;
      form.reset();
    }, 'Horario ocupado compartido.');
  }

  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const format = (value) => new Date(value).toLocaleString('es', { dateStyle: 'medium', timeStyle: 'short' });
  return <section className="content-card">
    <div className="section-title"><h2>Agenda compartida</h2><span>{zone}</span></div>
    <p>Comparte solo el horario en que estarás ocupado. La Agenda personal conserva sus detalles privados.</p>
    <form className="space-form" onSubmit={publish}>
      <label>Inicio del horario ocupado<input name="start" type="datetime-local" required /></label>
      <label>Fin del horario ocupado<input name="end" type="datetime-local" required /></label>
      <button disabled={busy}>Compartir horario ocupado</button>
    </form>
    {failed ? <p role="alert">No se pudo cargar la agenda compartida.</p> :
      entries === null ? <p role="status">Cargando agenda…</p> :
        entries.length === 0 ? <p>No hay compromisos ni horarios ocupados visibles.</p> :
          <ul className="space-rows">{entries.map((entry) => <li key={entry.id}>
            <div><strong>{entry.title ?? 'Ocupado'}</strong><span>{format(entry.starts_at)}{entry.ends_at && ` – ${format(entry.ends_at)}`}</span></div>
            {entry.profile_id === profileId && <button disabled={busy} onClick={() => runAction(async () => {
              const { error } = await supabase.from('space_busy_window').delete().eq('id', entry.id).eq('space_id', spaceId);
              if (error) throw error;
            }, 'Horario retirado.')}>Retirar horario</button>}
          </li>)}</ul>}
  </section>;
}
