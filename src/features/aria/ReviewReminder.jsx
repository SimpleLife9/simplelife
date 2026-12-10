import { useRef, useState } from 'react';
import { supabase } from '../../lib/supabase.js';

export function ReviewReminder({ owner, requestId }) {
  const [when, setWhen] = useState('');
  const [saved, setSaved] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const locked = useRef(false);
  async function approve(event) {
    event.preventDefault();
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    setError('');
    try {
      const result = await supabase.rpc('aria_approve_review_reminder', {
        p_owner: owner, p_request_id: requestId, p_when: new Date(when).toISOString(),
      });
      if (result.error) throw result.error;
      setSaved(true);
    } catch {
      setError('No se pudo confirmar el recordatorio. Comprueba el permiso y elige una fecha futura.');
    } finally {
      locked.current = false;
      setBusy(false);
    }
  }
  if (saved) return <p role="status">Recordatorio guardado en Tiempo y concentración.</p>;
  return <form onSubmit={approve}>
    <p>ARIA propone un recordatorio privado para revisar tus bloqueos.</p>
    <label>Fecha y hora local del recordatorio <input type="datetime-local" required value={when}
      disabled={busy} onChange={event => setWhen(event.target.value)} /></label>
    <button type="submit" disabled={busy || !when}>Confirmar y crear recordatorio</button>
    {error && <p role="alert">{error}</p>}
  </form>;
}
