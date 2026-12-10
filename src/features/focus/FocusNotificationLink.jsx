import { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase.js';

export function FocusNotificationLink({ profileId, onOpen }) {
  const [count, setCount] = useState(0);

  useEffect(() => {
    let active = true;
    let loading = false;
    let pending = false;
    async function refresh() {
      if (!active || document.hidden) return;
      if (loading) {
        pending = true;
        return;
      }
      loading = true;
      try {
        const preference = await supabase.from('focus_preference')
          .select('show_in_app').eq('owner_user_id', profileId).maybeSingle();
        if (!active || pending) return;
        if (preference.error || preference.data?.show_in_app === false) {
          setCount(0);
          return;
        }
        const due = await supabase.from('focus_due_occurrence')
          .select('reminder_id,occurrence_at').eq('owner_user_id', profileId)
          .is('acknowledged_at', null).limit(100);
        if (active && !pending) setCount(due.error ? 0 : (due.data?.length ?? 0));
      } catch {
        if (active && !pending) setCount(0);
      } finally {
        loading = false;
        if (active && pending) {
          pending = false;
          void refresh();
        }
      }
    }
    refresh();
    const interval = window.setInterval(refresh, 30_000);
    document.addEventListener('visibilitychange', refresh);
    window.addEventListener('simplelife:focus-notices-changed', refresh);
    return () => {
      active = false;
      window.clearInterval(interval);
      document.removeEventListener('visibilitychange', refresh);
      window.removeEventListener('simplelife:focus-notices-changed', refresh);
    };
  }, [profileId]);

  if (count === 0) return null;
  return <aside className="content-card" aria-label="Avisos privados">
    <p role="status">{count === 100 ? '100 o más' : count} {count === 1 ? 'aviso pendiente' : 'avisos pendientes'}</p>
    <button type="button" className="button button-secondary" onClick={onOpen}>Revisar avisos</button>
  </aside>;
}
