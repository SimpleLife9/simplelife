import { useEffect, useRef, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';

export function TaskReview({ owner }) {
  const [enabled, setEnabled] = useState(null);
  const [count, setCount] = useState(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const pending = useRef(null);
  const locked = useRef(false);
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let active = true;
    async function load() {
      try {
        const result = await supabase.from('aria_task_review_permission').select('enabled')
          .eq('owner_user_id', owner).maybeSingle();
        if (result.error) throw result.error;
        if (active) setEnabled(result.data?.enabled === true);
      } catch {
        if (active) setError('No se pudo consultar el permiso.');
      }
    }
    load();
    return () => { active = false; };
  }, [owner, attempt]);

  async function run(review) {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    setError('');
    setCount(null);
    try {
      if (review) {
        pending.current ??= uuidv7();
        const result = await supabase.rpc('aria_review_blocked_tasks', { p_owner: owner, p_request_id: pending.current });
        if (result.error) throw result.error;
        setCount(result.data);
      } else {
        const result = await supabase.rpc('aria_set_task_review', { p_owner: owner, p_enabled: !enabled });
        if (result.error) throw result.error;
        setEnabled(!enabled);
      }
      pending.current = null;
    } catch {
      setError('No se pudo completar la operación. Comprueba el permiso y vuelve a intentarlo.');
      setEnabled(null);
      setAttempt(value => value + 1);
    } finally {
      locked.current = false;
      setBusy(false);
    }
  }

  return <section aria-label="Revisión de bloqueos">
    <h3>Revisión de bloqueos</h3>
    <p>ARIA puede contar tus tareas bloqueadas para ayudarte a decidir qué revisar. Cada consulta guarda la fecha y el total en tu cuenta.</p>
    {enabled !== null && <button type="button" disabled={busy} onClick={() => run(false)}>
      {enabled ? 'Revocar permiso de revisión' : 'Autorizar revisión de bloqueos'}
    </button>}
    {enabled && <button type="button" disabled={busy} onClick={() => run(true)}>Revisar bloqueos</button>}
    {count !== null && <p role="status">{count === 0 ? 'No tienes tareas bloqueadas.' : `Tareas bloqueadas: ${count}. Revisa qué dependencia impide avanzar.`}</p>}
    {error && <p role="alert">{error}</p>}
    {enabled === null && error && <button type="button" onClick={() => setAttempt(value => value + 1)}>Volver a consultar permiso</button>}
  </section>;
}
