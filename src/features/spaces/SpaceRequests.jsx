import { useEffect, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';

export function SpaceRequests({ spaceId, profileId, members, refreshKey, runAction, busy }) {
  const [rows, setRows] = useState(null);
  const [failure, setFailure] = useState(false);
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const peers = members.filter((member) => member.profile_id !== profileId);
  const role = members.find((member) => member.profile_id === profileId)?.role;

  useEffect(() => {
    let active = true;
    supabase.from('space_request').select('id,title,context,proposed_at,time_zone,status,recipient_profile_id,pending_with_profile_id')
      .eq('space_id', spaceId).order('created_at', { ascending: false }).then(({ data, error }) => {
        if (!active) return;
        setFailure(Boolean(error));
        setRows(error ? [] : data);
      });
    return () => { active = false; };
  }, [spaceId, refreshKey]);

  function submit(event) {
    event.preventDefault();
    const form = event.currentTarget;
    const fields = new FormData(form);
    return runAction(async () => {
      const { error } = await supabase.from('space_request').insert({
        id: uuidv7(), space_id: spaceId, requester_profile_id: profileId,
        recipient_profile_id: fields.get('recipient'), title: fields.get('title').trim(),
        proposed_at: new Date(fields.get('when')).toISOString(), time_zone: zone,
      });
      if (error) throw error;
      form.reset();
    }, 'Solicitud enviada.');
  }

  return <section className="content-card">
    <div className="section-title"><h2>Solicitudes</h2></div>
    {peers.length > 0 && ['owner', 'admin', 'editor'].includes(role) && <form className="space-form" onSubmit={submit}>
      <label>Persona<select name="recipient" required>{peers.map((peer) => <option key={peer.profile_id} value={peer.profile_id}>{peer.profile_id.slice(-8)} · {peer.role}</option>)}</select></label>
      <label>Propuesta<input name="title" maxLength={240} required /></label>
      <label>Fecha y hora ({zone})<input name="when" type="datetime-local" required /></label>
      <button disabled={busy}>Enviar solicitud</button>
    </form>}
    {failure && <p role="alert">No se pudieron cargar las solicitudes.</p>}
    {!failure && (rows === null ? <p role="status">Cargando solicitudes…</p> : rows.length === 0 && <p>No hay solicitudes visibles.</p>)}
    <ul className="space-rows">{rows?.map((row) => <li key={row.id}>
      <div><strong>{row.title}</strong><span>{new Date(row.proposed_at).toLocaleString('es', { timeZone: row.time_zone })} · {row.time_zone}</span>
      <span>{{ requested: 'Pendiente', accepted: 'Aceptada', rejected: 'Rechazada', counterproposed: 'Contrapropuesta' }[row.status]}</span></div>
      {['requested', 'counterproposed'].includes(row.status) && (row.pending_with_profile_id ?? row.recipient_profile_id) === profileId &&
        <form className="space-form" onSubmit={(event) => {
          event.preventDefault();
          const decision = event.nativeEvent.submitter.value;
          const alternate = new FormData(event.currentTarget).get('alternate');
          return runAction(async () => {
            if (decision === 'counterpropose' && !alternate) throw new Error('Elige una fecha alternativa.');
            const args = { p_request_id: row.id, p_decision: decision };
            if (decision === 'counterpropose') Object.assign(args, { p_alternate_at: new Date(alternate).toISOString(), p_time_zone: zone });
            const { error } = await supabase.rpc('respond_space_request', args);
            if (error) throw error;
          }, 'Respuesta guardada.');
        }}>
          <button disabled={busy} value="accept">Aceptar</button>
          <button disabled={busy} value="reject">Rechazar</button>
          <label>Hora alternativa ({zone})<input name="alternate" type="datetime-local" /></label>
          <button disabled={busy} value="counterpropose">Contraproponer</button>
        </form>}
    </li>)}</ul>
  </section>;
}
