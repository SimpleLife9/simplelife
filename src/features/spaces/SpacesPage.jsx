import { useEffect, useMemo, useState } from 'react';
import { supabase } from '../../lib/supabase.js';
import { uuidv7 } from '../../lib/uuidv7.js';
import { SpaceRequests } from './SpaceRequests.jsx';
import { SpaceCalendar } from './SpaceCalendar.jsx';
import { SpaceCollaboration } from './SpaceCollaboration.jsx';

export function SpacesPage({ profile, refreshKey, runAction, busy }) {
  const [spaces, setSpaces] = useState([]);
  const [snapshot, setSnapshot] = useState(null);
  const [invitations, setInvitations] = useState([]);
  const [selected, setSelected] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [name, setName] = useState('');
  const [kind, setKind] = useState('family');
  const [inviteEmail, setInviteEmail] = useState('');
  const [inviteRole, setInviteRole] = useState('member');
  const [assignee, setAssignee] = useState('');
  const [taskTitle, setTaskTitle] = useState('');
  const [listTitle, setListTitle] = useState('');

  const selectedSpace = useMemo(() => spaces.find((space) => space.id === selected) || spaces[0], [spaces, selected]);
  const scopeKey = selectedSpace ? JSON.stringify([profile.id, selectedSpace.id, refreshKey]) : '';
  const readySpace = Boolean(scopeKey && snapshot?.key === scopeKey);
  const {members=[],tasks=[],lists=[]} = readySpace ? snapshot : {};
  const role = members.find((member) => member.profile_id === profile.id)?.role;
  const canInvite = ['owner','admin'].includes(role);
  const canCreate = ['owner','admin','editor'].includes(role);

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
      setSnapshot(null); setAssignee('');
      if (!selectedSpace) return;
      const [memberResult, taskResult, listResult] = await Promise.all([
        supabase.from('space_member').select('profile_id,role,status').eq('space_id', selectedSpace.id).eq('status', 'active'),
        supabase.from('shared_task').select('id,title,status,due_at,assignee_profile_id,created_by_profile_id').eq('space_id', selectedSpace.id).is('archived_at', null).order('created_at', { ascending: false }),
        supabase.from('shared_list').select('id,title,created_by_profile_id').eq('space_id', selectedSpace.id).is('archived_at', null).order('created_at', { ascending: false }),
      ]);
      if (!active) return;
      const failed = [memberResult, taskResult, listResult].find((result) => result.error);
      if (failed) { setLoadError(failed.error.message); return; }
      setSnapshot({key:scopeKey,members:memberResult.data || [],tasks:taskResult.data || [],lists:listResult.data || []});
    }
    loadSpace();
    return () => { active = false; };
  }, [scopeKey]);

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
      const { error } = await supabase.rpc('create_space_invitation', { p_space_id: selectedSpace.id, p_email: inviteEmail.trim().toLowerCase(), p_role: inviteRole });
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
      const { error } = await supabase.from('shared_task').insert({ id: uuidv7(), space_id: selectedSpace.id, title: taskTitle.trim(), created_by_profile_id: profile.id, assignee_profile_id: assignee || null });
      if (error) throw error;
      setTaskTitle(''); setAssignee('');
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

  const revoke = (member) => {
    if (!readySpace || !canInvite || member.role==='owner' || !window.confirm('¿Revocar el acceso de este miembro y retirar su disponibilidad compartida?')) return;
    return runAction(async()=>{const {error}=await supabase.rpc('revoke_space_member',{p_space_id:selectedSpace.id,p_profile_id:member.profile_id});if(error)throw error;},'Acceso revocado.');
  };
  const changeRole = (member, nextRole) => {
    if (!readySpace || role!=='owner' || member.role==='owner' || member.role===nextRole || !window.confirm('¿Cambiar los permisos de este miembro?')) return;
    return runAction(async()=>{const {error}=await supabase.rpc('set_space_member_role',{p_space_id:selectedSpace.id,p_profile_id:member.profile_id,p_role:nextRole});if(error)throw error;},'Rol actualizado.');
  };
  const complete = (task) => runAction(async()=>{const {error}=await supabase.rpc('complete_shared_task',{p_task_id:task.id});if(error)throw error;},'Tarea completada.');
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
      <section className="content-card"><label className="space-picker">Espacio<select aria-label="Espacio" value={selectedSpace?.id || ''} onChange={(event) => {setSelected(event.target.value);setTaskTitle('');setListTitle('');setInviteEmail('');setAssignee('');}}>{spaces.map((space) => <option key={space.id} value={space.id}>{space.name} · {space.kind}</option>)}</select></label>
        {selectedSpace && <>
          <div className="section-title"><h2>{selectedSpace.name}</h2><span>{members.length} miembro{members.length === 1 ? '' : 's'} visibles según tu rol</span></div>
          {readySpace && canInvite && <form className="space-form" onSubmit={invite}><label>Invitar por correo<input type="email" value={inviteEmail} onChange={(event) => setInviteEmail(event.target.value)} required placeholder="persona@ejemplo.com" /></label><label>Rol de invitación<select value={inviteRole} onChange={e=>setInviteRole(e.target.value)}><option value="member">Miembro</option><option value="viewer">Solo lectura</option></select></label><button className="button button-primary" disabled={busy}>Preparar invitación</button></form>}
          <ul className="space-rows">{members.map((member) => <li key={member.profile_id}><strong>{member.profile_id === profile.id ? 'Tú' : 'Miembro del espacio'}</strong><span className="space-role">{member.role}</span>{role==='owner' && member.role!=='owner' && <label>Rol de {member.profile_id.slice(-8)}<select value={member.role} disabled={busy} onChange={e=>changeRole(member,e.target.value)}>{['admin','editor','member','viewer'].map(r=><option key={r} value={r}>{r}</option>)}</select></label>}{canInvite && member.role!=='owner' && <button type="button" disabled={busy} onClick={()=>revoke(member)}>Revocar acceso</button>}</li>)}</ul>
        </>}
      </section>
      {selectedSpace && !readySpace && <p role="status">Cargando contenido del espacio…</p>}
      {readySpace && <div className="space-content-grid">
        <section className="content-card"><div className="section-title"><h2>Tareas compartidas</h2><span>{tasks.length} tareas</span></div>{canCreate && <form className="space-form" onSubmit={createTask}><label>Nueva tarea<input value={taskTitle} onChange={(event) => setTaskTitle(event.target.value)} required maxLength={240} /></label><label>Responsable<select value={assignee} onChange={e=>setAssignee(e.target.value)}><option value="">Sin asignar</option>{members.map(m=><option key={m.profile_id} value={m.profile_id}>{m.profile_id===profile.id?'Tú':m.profile_id.slice(-8)} · {m.role}</option>)}</select></label><button className="button button-primary" disabled={busy}>Añadir</button></form>}<ul className="space-rows">{tasks.map((task) => <li key={task.id}><strong>{task.title}</strong><span className="space-role">{task.status}</span>{task.assignee_profile_id===profile.id && ['owner','admin','editor','member'].includes(role) && ['todo','in_progress'].includes(task.status) && <button disabled={busy} onClick={()=>complete(task)}>Completar tarea</button>}</li>)}</ul></section>
        <section className="content-card"><div className="section-title"><h2>Listas compartidas</h2><span>{lists.length} listas</span></div>{canCreate && <form className="space-form" onSubmit={createList}><label>Nueva lista<input value={listTitle} onChange={(event) => setListTitle(event.target.value)} required maxLength={160} /></label><button className="button button-primary" disabled={busy}>Añadir</button></form>}<ul className="space-rows">{lists.map((list) => <li key={list.id}><strong>{list.title}</strong><span className="space-role">Compartida</span></li>)}</ul></section>
      </div>}
      {readySpace && <SpaceCollaboration key={scopeKey} spaceId={selectedSpace.id} profileId={profile.id} role={role} members={members} tasks={tasks} lists={lists} runAction={runAction} busy={busy} />}
      {readySpace && <SpaceRequests key={selectedSpace.id} spaceId={selectedSpace.id} profileId={profile.id} members={members} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
      {readySpace && <SpaceCalendar key={selectedSpace.id} spaceId={selectedSpace.id} profileId={profile.id} refreshKey={refreshKey} runAction={runAction} busy={busy} />}
    </>}
    {loadError && <p className="space-error" role="alert">{loadError}</p>}
  </div>;
}
