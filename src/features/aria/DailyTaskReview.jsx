import { useEffect } from 'react';
import { uuidv7 } from '../../lib/uuidv7.js';
import { supabase } from '../../lib/supabase.js';

export function DailyTaskReview({ owner }) {
  useEffect(() => {
    let running = false;
    const controller = new AbortController();
    async function review() {
      if (running || document.hidden || navigator.onLine === false) return;
      running = true;
      try {
        // The database checks consent under lock and deduplicates across devices.
        await supabase.rpc('aria_daily_task_review', { p_owner: owner, p_request_id: uuidv7() })
          .abortSignal(controller.signal);
      } finally {
        running = false;
      }
    }
    review();
    document.addEventListener('visibilitychange', review);
    window.addEventListener('simplelife:aria-daily-enabled', review);
    window.addEventListener('online', review);
    return () => {
      controller.abort();
      document.removeEventListener('visibilitychange', review);
      window.removeEventListener('simplelife:aria-daily-enabled', review);
      window.removeEventListener('online', review);
    };
  }, [owner]);
  return null;
}
