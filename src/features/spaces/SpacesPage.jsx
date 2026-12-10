import { useEffect, useMemo, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';
import { SpaceRequests } from './SpaceRequests.jsx';
import { SpaceCalendar } from './SpaceCalendar.jsx';

export function SpacesPage({ profile, refreshKey, runAction, busy }) {
  const [spaces, setSpaces] = useState([]);
  const [members, setMembers] = useState([]);
  const [invitations, setInvitations] = useState([]);
  const [tasks, setTasks] = useState([]);
  const [lists, setLists] = useState([]);
  const [selected, setSelected] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [name, setName] = useState('');
  const [kind, setKind] = useState('family');
  const [inviteEmail, setInviteEmail] = useState('');
  const [taskTitle, setTaskTitle] = useState('');
  const [listTitle, setListTitle] = useState('');

  const selectedSpace = useMemo(() => spaces.find((space) => space.id === selected) || spaces[0], [spaces, selected]);
  const canInvite = members.some((member) => member.profile_id === profile.id && ['owner', 'admin'].includes(member.role));

  useEffect(() => {
    let active = true;
    async function load() {
      setLoading(true);
      setLoadError('');
      const { data: { user } = {} } = await supabase.auth.getUser();
      if (!active) return;
      const [spaceResult, inviteResult] = await Promise.all([
        supabase.from('shared_space').select('id,name,kind,owner_profile_id,created_at').is('archived_at', null).order('created_at'),
        supabase.from('space_invitation').select('id,space_id,invitee_email,role,status,expires_at,created_at').eq('status', 'pending').eq('invitee_email', (user?.email || '').toLowerCase()).order('created_at', { ascending: false }),
      ]);
      if (!active) return;
      if (spaceResult.error || inviteResult.error) {
        setLoadError(spaceResult.error?.message || inviteResult.error?.message || 'No se pudieron cargar los espacios.');
        setLoading(false);
        return;
      }
      setSpaces(spaceResult.data || []);
      setInvitations(inviteResult.data || []);
      setSelected((current) => current || spaceResult.data?.[0]?.id || '');
      setLoading(false);
    }
    load();
    return () => { active = false; };
  }, [profile.id, refreshKey]);

  useEffect(() => {
    let active = true;
    async function loadSpace() {
      if (!selectedSpace) { setMembers([]); setTasks([]); setLists([]); return; }
      const [memberResult, taskResult, listResult] = await Promise.all([
        supabase.from('space_member').select('profile_id,role,status').eq('space_id', selectedSpace.id).eq('status', 'active'),
        supabase.from('shared_task').select('id,title,status,due_at,assignee_profile_id,created_by_profile_id').eq('space_id', selectedSpace.id).is('archived_at', null).order('created_at', { ascending: false }),
        supabase.from('shared_list').select('id,title,created_by_profile_id').eq('space_id', selectedSpace.id).is('archived_at', null).order('created_at', { ascending: false }),
      ]);
      if (!active) return;
      const failed = [memberResult, taskResult, listResult].find((result) => result.error);
      if (failed) { setLoadError(failed.error.message); return; }
      setMembers(memberResult.data || []); setTasks(taskResult.data || []); setLists(listResult.data || []);
    }
    loadSpace();
    return () => { active = false; };
  }, [selectedSpace?.id, refreshKey]);

  const createSpace = async (event) => {
    event.preventDefault();
    if (!name.trim()) return;
    await runAction(async () => {
      const { error } = await supabase.rpc('create_shared_space', { p_name: name.trim(), p_kind: kind });
      if (error) throw error;
      setName('');
    }, 'Espacio privado creado.');
  };

  const invite = async (event) => {
    event.preventDefault();
    if (!selectedSpace || !inviteEmail.trim()) return;
    await runAction(async () => {
      const { error } = await supabase.rpc('create_space_invitation', { p_space_id: selectedSpace.id, p_email: inviteEmail.trim().toLowerCase(), p_role: 'member' });
      if (error) throw error;
      setInviteEmail('');
    }, 'Invitación preparada. La otra persona debe entrar con ese correo y aceptarla.');
  };

  const acceptInvite = async (invitationId) => runAction(async () => {
    const { error } = await supabase.rpc('accept_space_invitation', { p_invitation_id: invitationId });
    if (error) throw error;
  }, 'Invitación aceptada.');

  const createTask = async (event) => {
    event.preventDefault();
    if (!selectedSpace || !taskTitle.trim()) return;
    await runAction(async () => {
      const { error } = await supabase.from('shared_task').insert({ id: uuidv7(), space_id: selectedSpace.id, title: taskTitle.trim(), created_by_profile_id: profile.id });
      if (error) throw error;
      setTaskTitle('');
    }, 'Tarea compartida creada.');
  };

  const createList = async (event) => {
    event.preventDefault();
    if (!selectedSpace || !listTitle.trim()) return;
    await runAction(async () => {
      const { error } = await supabase.from('shared_list').insert({ id: uuidv7(), space_id: selectedSpace.id, title: listTitle.trim(), created_by_profile_id: profile.id });
      if (error) throw error;
      setListTitle('');
    }, 'Lista compartida creada.');
  };

  if (loading) return <section className="content-card"><p role="status">Cargando espacios…</p></section>;

  return <div className="spaces-page">
    <section className="content-card">
      <div className="section-title"><h2>Crear un espacio</h2><span>Privado hasta que invites miembros</span></div>
      <form className="space-form" onSubmit={createSpace}>
        <label>Nombre<input value={name} onChange={(event) => setName(event.target.value)} maxLength={120} required placeholder="Familia, equipo…" /></label>
        <label>Tipo<select value={kind} onChange={(event) => setKind(event.target.value)}><option value="family">Familia</option><option value="work">Trabajo</option><option value="other">Otro</option></select></label>
        <button className="button button-primary" disabled={busy}>Crear</button>
      </form>
    </section>

    {invitations.length > 0 && <section className="content-card"><div className="section-title"><h2>Invitaciones pendientes</h2><span>Solo para tu cuenta autenticada</span></div><ul className="space-rows">{invitations.map((invitation) => <li key={invitation.id}><div><strong>{invitation.invitee_email}</strong><small>Acceso: {invitation.role} · vence {new Date(invitation.expires_at).toLocaleDateString()}</small></div><button className="button button-secondary" disabled={busy} onClick={() => acceptInvite(invitation.id)}>Aceptar invitación</button></li>)}</ul></section>}

    {spaces.length === 0 ? <section className="content-card"><p className="muted">Aún no tienes espacios compartidos. Los datos de tu vida personal permanecen privados.</p></section> : <>
      <section className="content-card"><label className="space-picker">Espacio<select value={selectedSpace?.id || ''} onChange={(event) => setSelected(event.target.value)}>{spaces.map((space) => <option key={space.id} value={space.id}>{space.name} · {space.kind}</option>)}</select></label>
        {selectedSpace && <>
          <div className="section-title"><h2>{selectedSpace.name}</h2><span>{members.length} miembro{members.length === 1 ? '' : 's'} visibles según tu rol</span></div>
          {canInvite && <form className="space-form" onSubmit={invite}><label>Invitar por correo<input type="email" value={inviteEmail} onChange={(event) => setInviteEmail(event.target.value)} required placeholder="persona@ejemplo.com" /></label><button className="button button-primary" disabled={busy}>Preparar invitación</button></form>}
          <ul className="space-rows">{members.map((member) => <li key={member.profile_id}><strong>{member.profile_id === profile.id ? 'Tú' : 'Miembro del espacio'}</strong><span className="space-role">{member.role}</span></li>)}</ul>
        </>}
      </section>
      {selectedSpace && <div className="space-content-grid">
        <section className="content-card"><div className="section-title"><h2>Tareas compartidas</h2><span>{tasks.length} tareas</span></div><form className="space-form" onSubmit={createTask}><label>Nueva tarea<input value={taskTitle} onChange={(event) => setTaskTitle(event.target.value)} required maxLength={240} /></label><button className="button button-primary" disabled={busy}>Añadir</button></form><ul className="space-rows">{tasks.map((task) => <li key={task.id}><strong>{task.title}</strong><span className="space-role">{task.status}</span></li>)}</ul></section>
        <section className="content-card"><div className="section-title"><h2>Listas compartidas</h2><span>{lists.length} listas</span></div><form className="space-form" onSubmit={createList}><label>Nueva lista<input value={listTitle} onChange={(event) => setListTitle(event.target.value)} required maxLength={160} /></label><button className="button button-primary" disabled={busy}>Añadir</button></form><ul className="space-rows">{lists.map((list) => <li key={list.id}><strong>{list.title}</strong><span className="space-role">Compartida</span></li>)}</ul></section>
      </div>}
      {selectedSpace && <SpaceRequests key={selectedSpace.id} spaceId={selectedSpace.id} profileId={profile.id} members={members} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {selectedSpace && <SpaceCalendar key={selectedSpace.id} spaceId={selectedSpace.id} profileId={profile.id} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
    </>}
    {loadError && <p className="space-error" role="alert">{loadError}</p>}
  </div>;
}
