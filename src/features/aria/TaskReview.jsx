import { useEffect, useRef, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';
import { reviewTrend } from './reviewTrend.js';
import { ReviewReminder } from './ReviewReminder.jsx';

export function TaskReview({ owner }) {
  const [enabled, setEnabled] = useState(null);
  const [daily, setDaily] = useState(false);
  const [background, setBackground] = useState(false);
  const [suggestReminder, setSuggestReminder] = useState(true);
  const [feedback, setFeedback] = useState(null);
  const [count, setCount] = useState(null);
  const [reviewId, setReviewId] = useState(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [history, setHistory] = useState(null);
  const [compare, setCompare] = useState(false);
  const trend = compare && history ? reviewTrend(history) : null;
  const pending = useRef(null);
  const locked = useRef(false);
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let active = true;
    async function load() {
      try {
        const result = await supabase.from('aria_task_review_permission').select('enabled,daily_review,background_review,suggest_reminder')
          .eq('owner_user_id', owner).maybeSingle();
        if (result.error) throw result.error;
        if (active) {
          setEnabled(result.data?.enabled === true);
          setDaily(result.data?.daily_review === true);
          setBackground(result.data?.background_review === true);
          setSuggestReminder(result.data?.suggest_reminder !== false);
        }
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
    setFeedback(null);
    setHistory(null);
    try {
      if (review) {
        pending.current ??= uuidv7();
        const result = await supabase.rpc('aria_review_blocked_tasks', { p_owner: owner, p_request_id: pending.current });
        if (result.error) throw result.error;
        setCount(result.data);
        setReviewId(pending.current);
      } else {
        const result = await supabase.rpc('aria_set_task_review', { p_owner: owner, p_enabled: !enabled });
        if (result.error) throw result.error;
        setEnabled(!enabled);
        if (enabled) { setDaily(false); setBackground(false); }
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

  async function toggleDaily() {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    setError('');
    try {
      const result = await supabase.from('aria_task_review_permission')
        .update({ daily_review: !daily }).eq('owner_user_id', owner).eq('enabled', true)
        .select('daily_review').single();
      if (result.error) throw result.error;
      setDaily(result.data.daily_review);
      if (result.data.daily_review) window.dispatchEvent(new Event('simplelife:aria-daily-enabled'));
    } catch {
      setError('No se pudo actualizar la revisión diaria.');
      setAttempt(value => value + 1);
    } finally {
      locked.current = false;
      setBusy(false);
    }
  }

  async function toggleBackground() {
    if (locked.current) return;
    locked.current = true;
    setBusy(true); setError('');
    try {
      const result = await supabase.from('aria_task_review_permission')
        .update({ background_review: !background }).eq('owner_user_id', owner).eq('enabled', true)
        .select('background_review').single();
      if (result.error) throw result.error;
      setBackground(result.data.background_review === true);
    } catch {
      setError('No se pudo confirmar el permiso de revisión con la aplicación cerrada.');
      setAttempt(value => value + 1);
    } finally { locked.current = false; setBusy(false); }
  }

  async function learn(preference) {
    if (locked.current || !reviewId || feedback !== null) return;
    locked.current = true; setBusy(true); setError('');
    try {
      const result = await supabase.rpc('aria_record_review_feedback', {
        p_owner: owner, p_request_id: reviewId, p_suggest_reminder: preference,
      });
      if (result.error || result.data !== preference) throw Error('feedback_not_confirmed');
      setSuggestReminder(preference); setFeedback(preference);
    } catch { setError('No se confirmó tu preferencia.'); }
    finally { locked.current = false; setBusy(false); }
  }

  async function readHistory() {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    setError('');
    setCompare(false);
    try {
      const result = await supabase.from('aria_task_review_receipt')
        .select('request_id,created_at,blocked_count,background_run,feedback_suggest_reminder,feedback_at').eq('owner_user_id', owner)
        .order('created_at', { ascending: false }).limit(10);
      if (result.error) throw result.error;
      setHistory(result.data ?? []);
    } catch {
      setError('No se pudo cargar tu historial de revisiones.');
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
    {enabled && <label><input type="checkbox" disabled={busy} checked={daily} onChange={toggleDaily} />
      Autorizar una revisión automática al abrir o volver a la aplicación, una vez por día UTC</label>}
    {enabled && <label><input type="checkbox" disabled={busy} checked={background} onChange={toggleBackground} />
      Autorizar revisión en el servidor con la aplicación cerrada, una vez por día UTC (solo recuento privado)</label>}
    {count !== null && <p role="status">{count === 0 ? 'No tienes tareas bloqueadas.' : `Tareas bloqueadas: ${count}. Revisa qué dependencia impide avanzar.`}</p>}
    {enabled && count > 0 && reviewId && <>
      {suggestReminder && <ReviewReminder key={reviewId} owner={owner} requestId={reviewId} />}
      <p>Aprendizaje confirmado: elige si quieres que ARIA te sugiera recordatorios en futuras revisiones de bloqueos.</p>
      <button type="button" disabled={busy || feedback !== null} onClick={() => learn(true)}>Confirmar que sugiera recordatorios</button>
      <button type="button" disabled={busy || feedback !== null} onClick={() => learn(false)}>Confirmar que no sugiera recordatorios</button>
      {feedback !== null && <p role="status">Preferencia guardada para futuras revisiones.</p>}
    </>}
    <button type="button" disabled={busy} onClick={history === null ? readHistory : () => setHistory(null)}>
      {history === null ? 'Consultar historial de revisiones' : 'Ocultar historial de revisiones'}
    </button>
    {history && (history.length ? <ol aria-label="Últimas revisiones">{history.map(row =>
      <li key={row.request_id}><time dateTime={row.created_at}>{new Date(row.created_at).toLocaleString('es')}</time>
        {' · '}{row.blocked_count} tareas bloqueadas{row.background_run ? ' · Revisión en servidor' : ''}{row.feedback_at ? (row.feedback_suggest_reminder ? ' · Sugerir recordatorios' : ' · No sugerir recordatorios') : ''}</li>)}</ol> : <p>Todavía no hay revisiones.</p>)}
    {history?.length > 0 && <label><input type="checkbox" checked={compare} onChange={event => setCompare(event.target.checked)} />
      Comparar mis dos últimos días observados</label>}
    {history && compare && <p role="status">{trend
      ? `Cambio de tareas bloqueadas del ${trend.previous} al ${trend.latest} (UTC): ${trend.change > 0 ? '+' : ''}${trend.change}.`
      : 'Se necesitan revisiones de dos días distintos.'}</p>}
    {error && <p role="alert">{error}</p>}
    {enabled === null && error && <button type="button" onClick={() => setAttempt(value => value + 1)}>Volver a consultar permiso</button>}
  </section>;
}
