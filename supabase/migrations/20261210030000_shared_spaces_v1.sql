-- SL-08 shared spaces v1. Additive only; personal owner-private tables and policies remain unchanged.
CREATE TABLE public.shared_space (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(),
 name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 120),
 kind text NOT NULL CHECK (kind IN ('family','work','other')),
 owner_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), archived_at timestamptz,
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE TABLE public.space_member (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(), space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 role text NOT NULL CHECK (role IN ('owner','admin','editor','member','viewer')),
 status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','revoked')),
 invited_by_profile_id uuid REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 joined_at timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz,
 UNIQUE(space_id,profile_id), UNIQUE(id,space_id),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 CHECK ((status='active' AND revoked_at IS NULL) OR (status='revoked' AND revoked_at IS NOT NULL))
);
CREATE UNIQUE INDEX space_one_active_owner ON public.space_member(space_id) WHERE role='owner' AND status='active';
CREATE TABLE public.space_invitation (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(), space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 invitee_email text NOT NULL CHECK (invitee_email=lower(btrim(invitee_email)) AND length(invitee_email) BETWEEN 3 AND 320),
 role text NOT NULL CHECK (role IN ('member','viewer')), status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','revoked','expired')),
 invited_by_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz NOT NULL DEFAULT (now()+interval '7 days'), responded_at timestamptz,
 CHECK (expires_at>created_at), CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE UNIQUE INDEX space_invite_one_pending_email ON public.space_invitation(space_id,invitee_email) WHERE status='pending';
CREATE TABLE public.space_object_acl (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(), space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 object_type text NOT NULL CHECK (object_type IN ('space','task','list','list_item','request','commitment')),
 object_id uuid NOT NULL, subject_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 action text NOT NULL CHECK (action IN ('view','create','edit','assign','comment','respond','complete','administer')),
 effect text NOT NULL CHECK (effect IN ('allow','deny')), granted_by_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), UNIQUE(space_id,object_type,object_id,subject_profile_id,action),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE TABLE public.shared_task (
 id uuid PRIMARY KEY, space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 240), description text,
 status text NOT NULL DEFAULT 'todo' CHECK (status IN ('todo','in_progress','completed','cancelled')),
 assignee_profile_id uuid REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 due_at timestamptz, time_zone text NOT NULL DEFAULT 'UTC' CHECK (length(time_zone) BETWEEN 1 AND 64),
 created_by_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), archived_at timestamptz,
 UNIQUE(id,space_id), CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 FOREIGN KEY (space_id,assignee_profile_id) REFERENCES public.space_member(space_id,profile_id) DEFERRABLE INITIALLY DEFERRED
);
CREATE TABLE public.shared_list (
 id uuid PRIMARY KEY, space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 160), created_by_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(), archived_at timestamptz,
 UNIQUE(id,space_id), CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE TABLE public.shared_list_item (
 id uuid PRIMARY KEY, space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 list_id uuid NOT NULL, title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 240), quantity text,
 status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','done','removed')), created_by_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 FOREIGN KEY (list_id,space_id) REFERENCES public.shared_list(id,space_id) ON DELETE RESTRICT
);
CREATE TABLE public.space_comment (
 id uuid PRIMARY KEY, space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 object_type text NOT NULL CHECK (object_type IN ('task','list','list_item','request')),
 object_id uuid NOT NULL, body text NOT NULL CHECK (length(btrim(body)) BETWEEN 1 AND 2000),
 author_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT, created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE TABLE public.space_request (
 id uuid PRIMARY KEY, space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 requester_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 recipient_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 pending_with_profile_id uuid REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 240), context text,
 proposed_at timestamptz NOT NULL, time_zone text NOT NULL CHECK (length(time_zone) BETWEEN 1 AND 64),
 status text NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','accepted','rejected','counterproposed')),
 revision int NOT NULL DEFAULT 1 CHECK (revision>0), response_note text, responded_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(id,space_id), CHECK (requester_profile_id<>recipient_profile_id),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 FOREIGN KEY (space_id,requester_profile_id) REFERENCES public.space_member(space_id,profile_id),
 FOREIGN KEY (space_id,recipient_profile_id) REFERENCES public.space_member(space_id,profile_id),
 FOREIGN KEY (space_id,pending_with_profile_id) REFERENCES public.space_member(space_id,profile_id)
);
CREATE TABLE public.space_commitment (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(), space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 request_id uuid NOT NULL UNIQUE, owner_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 title text NOT NULL, starts_at timestamptz NOT NULL, time_zone text NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY (request_id,space_id) REFERENCES public.space_request(id,space_id) ON DELETE RESTRICT,
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);
CREATE TABLE public.space_audit_event (
 id uuid PRIMARY KEY DEFAULT private.uuidv7(), space_id uuid NOT NULL REFERENCES public.shared_space(id) ON DELETE RESTRICT,
 actor_profile_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 action text NOT NULL, object_type text NOT NULL, object_id uuid, metadata jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(metadata)='object'), created_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128)
);

CREATE OR REPLACE FUNCTION public.space_action_allowed(p_space_id uuid,p_action text,p_object_type text DEFAULT NULL,p_object_id uuid DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 WITH actor AS (
  SELECT m.profile_id,m.role FROM public.space_member m
  JOIN public.user_profile p ON p.id=m.profile_id
  WHERE m.space_id=p_space_id AND m.status='active' AND p.auth_user_id=auth.uid() AND p.account_status='active'
 ), override AS (
  SELECT a.effect FROM public.space_object_acl a JOIN actor x ON x.profile_id=a.subject_profile_id
  WHERE a.space_id=p_space_id AND a.action=p_action AND a.object_type=coalesce(p_object_type,'space')
    AND a.object_id=coalesce(p_object_id,p_space_id)
 )
 SELECT CASE
  WHEN NOT EXISTS(SELECT 1 FROM actor) THEN false
  WHEN EXISTS(SELECT 1 FROM actor WHERE role='owner') THEN true
  WHEN EXISTS(SELECT 1 FROM override WHERE effect='deny') THEN false
  WHEN EXISTS(SELECT 1 FROM override WHERE effect='allow') THEN true
  ELSE EXISTS(SELECT 1 FROM actor WHERE
   role IN ('owner','admin') OR
   (role='editor' AND p_action IN ('view','create','edit','assign','comment','respond','complete')) OR
   (role='member' AND p_action IN ('view','comment','respond','complete')) OR
   (role='viewer' AND p_action='view'))
 END
$$;
ALTER FUNCTION public.space_action_allowed(uuid,text,text,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.space_action_allowed(uuid,text,text,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.space_action_allowed(uuid,text,text,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_shared_space(p_name text,p_kind text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_profile uuid; v_space uuid;
BEGIN
 SELECT id INTO v_profile FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_profile IS NULL THEN RAISE EXCEPTION 'Active profile required' USING ERRCODE='42501'; END IF;
 IF length(btrim(p_name)) NOT BETWEEN 1 AND 120 OR p_kind NOT IN ('family','work','other') THEN RAISE EXCEPTION 'Invalid shared space' USING ERRCODE='22023'; END IF;
 INSERT INTO public.shared_space(name,kind,owner_profile_id) VALUES(btrim(p_name),p_kind,v_profile) RETURNING id INTO v_space;
 INSERT INTO public.space_member(space_id,profile_id,role,invited_by_profile_id) VALUES(v_space,v_profile,'owner',v_profile);
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(v_space,v_profile,'space.created','space',v_space);
 RETURN v_space;
END $$;
ALTER FUNCTION public.create_shared_space(text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_shared_space(text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_shared_space(text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_space_invitation(p_space_id uuid,p_email text,p_role text DEFAULT 'member')
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_actor uuid; v_id uuid; v_email text;
BEGIN
 SELECT p.id INTO v_actor FROM public.user_profile p JOIN public.space_member m ON m.profile_id=p.id
 WHERE p.auth_user_id=auth.uid() AND p.account_status='active' AND m.space_id=p_space_id AND m.status='active' AND m.role IN ('owner','admin');
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Space administrator required' USING ERRCODE='42501'; END IF;
 v_email:=lower(btrim(p_email));
 IF v_email IS NULL OR length(v_email) NOT BETWEEN 3 AND 320 OR position('@' in v_email)<2 OR p_role NOT IN ('member','viewer') THEN RAISE EXCEPTION 'Invalid invitation' USING ERRCODE='22023'; END IF;
 UPDATE public.space_invitation SET status='expired' WHERE space_id=p_space_id AND invitee_email=v_email AND status='pending' AND expires_at<=now();
 INSERT INTO public.space_invitation(space_id,invitee_email,role,invited_by_profile_id) VALUES(p_space_id,v_email,p_role,v_actor) RETURNING id INTO v_id;
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(p_space_id,v_actor,'invitation.created','invitation',v_id);
 RETURN v_id;
END $$;
ALTER FUNCTION public.create_space_invitation(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_space_invitation(uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_space_invitation(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.accept_space_invitation(p_invitation_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_inv public.space_invitation%ROWTYPE; v_profile uuid; v_email text;
BEGIN
 SELECT lower(btrim(email)) INTO v_email FROM auth.users WHERE id=auth.uid() AND email_confirmed_at IS NOT NULL;
 IF v_email IS NULL THEN RAISE EXCEPTION 'Verified email required' USING ERRCODE='42501'; END IF;
 SELECT id INTO v_profile FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_profile IS NULL THEN RAISE EXCEPTION 'Active profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_inv FROM public.space_invitation WHERE id=p_invitation_id FOR UPDATE;
 IF NOT FOUND OR v_inv.invitee_email<>v_email THEN RAISE EXCEPTION 'Invitation unavailable' USING ERRCODE='42501'; END IF;
 IF v_inv.status='accepted' AND EXISTS(SELECT 1 FROM public.space_member WHERE space_id=v_inv.space_id AND profile_id=v_profile AND status='active') THEN RETURN v_inv.space_id; END IF;
 IF v_inv.status<>'pending' OR v_inv.expires_at<=now() THEN RAISE EXCEPTION 'Invitation is no longer active' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_member WHERE space_id=v_inv.space_id AND profile_id=v_profile AND status='active') THEN
  -- An invitation cannot downgrade or silently change an existing active role.
  NULL;
 ELSE
  INSERT INTO public.space_member(space_id,profile_id,role,status,invited_by_profile_id) VALUES(v_inv.space_id,v_profile,v_inv.role,'active',v_inv.invited_by_profile_id)
  ON CONFLICT(space_id,profile_id) DO UPDATE SET role=EXCLUDED.role,status='active',revoked_at=NULL,joined_at=now(),invited_by_profile_id=EXCLUDED.invited_by_profile_id;
 END IF;
 UPDATE public.space_invitation SET status='accepted',responded_at=now() WHERE id=v_inv.id;
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(v_inv.space_id,v_profile,'invitation.accepted','invitation',v_inv.id);
 RETURN v_inv.space_id;
END $$;
ALTER FUNCTION public.accept_space_invitation(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.accept_space_invitation(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.accept_space_invitation(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.respond_space_request(p_request_id uuid,p_decision text,p_alternate_at timestamptz DEFAULT NULL,p_time_zone text DEFAULT NULL,p_note text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_req public.space_request%ROWTYPE; v_actor uuid; v_commitment uuid;
BEGIN
 SELECT id INTO v_actor FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Active profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_req FROM public.space_request WHERE id=p_request_id FOR UPDATE;
 IF NOT FOUND OR coalesce(v_req.pending_with_profile_id,v_req.recipient_profile_id)<>v_actor OR NOT public.space_action_allowed(v_req.space_id,'respond','request',v_req.id) THEN RAISE EXCEPTION 'Request response not allowed' USING ERRCODE='42501'; END IF;
 IF v_req.status='accepted' AND p_decision='accept' THEN SELECT id INTO v_commitment FROM public.space_commitment WHERE request_id=v_req.id; RETURN v_commitment; END IF;
 IF v_req.status<>'requested' AND v_req.status<>'counterproposed' THEN RAISE EXCEPTION 'Request is already resolved' USING ERRCODE='22023'; END IF;
 IF (SELECT count(*) FROM public.space_member m JOIN public.user_profile p ON p.id=m.profile_id WHERE m.space_id=v_req.space_id AND m.profile_id IN (v_req.requester_profile_id,v_req.recipient_profile_id) AND m.status='active' AND p.account_status='active')<>2 THEN RAISE EXCEPTION 'Both request participants must remain active' USING ERRCODE='42501'; END IF;
 IF p_decision='accept' THEN
  UPDATE public.space_request SET status='accepted',responded_at=now(),response_note=left(p_note,2000),updated_at=now() WHERE id=v_req.id;
  INSERT INTO public.space_commitment(space_id,request_id,owner_profile_id,title,starts_at,time_zone) VALUES(v_req.space_id,v_req.id,v_req.recipient_profile_id,v_req.title,v_req.proposed_at,v_req.time_zone)
  ON CONFLICT(request_id) DO NOTHING RETURNING id INTO v_commitment;
  IF v_commitment IS NULL THEN SELECT id INTO v_commitment FROM public.space_commitment WHERE request_id=v_req.id; END IF;
  INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(v_req.space_id,v_actor,'request.accepted','request',v_req.id);
 ELSIF p_decision='reject' THEN
  UPDATE public.space_request SET status='rejected',responded_at=now(),response_note=left(p_note,2000),updated_at=now() WHERE id=v_req.id;
  INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(v_req.space_id,v_actor,'request.rejected','request',v_req.id);
 ELSIF p_decision='counterpropose' AND p_alternate_at IS NOT NULL AND p_time_zone IS NOT NULL AND length(p_time_zone) BETWEEN 1 AND 64 THEN
  UPDATE public.space_request SET status='counterproposed',pending_with_profile_id=CASE WHEN v_actor=v_req.recipient_profile_id THEN v_req.requester_profile_id ELSE v_req.recipient_profile_id END,proposed_at=p_alternate_at,time_zone=p_time_zone,revision=revision+1,responded_at=now(),response_note=left(p_note,2000),updated_at=now() WHERE id=v_req.id;
  INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id,metadata) VALUES(v_req.space_id,v_actor,'request.counterproposed','request',v_req.id,jsonb_build_object('revision',v_req.revision+1));
 ELSE RAISE EXCEPTION 'Invalid request decision' USING ERRCODE='22023'; END IF;
 RETURN v_commitment;
END $$;
ALTER FUNCTION public.respond_space_request(uuid,text,timestamptz,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.respond_space_request(uuid,text,timestamptz,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.respond_space_request(uuid,text,timestamptz,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.complete_shared_task(p_task_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_task public.shared_task%ROWTYPE; v_actor uuid;
BEGIN
 SELECT id INTO v_actor FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Active profile required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_task FROM public.shared_task WHERE id=p_task_id FOR UPDATE;
 IF NOT FOUND OR v_task.assignee_profile_id IS DISTINCT FROM v_actor OR NOT public.space_action_allowed(v_task.space_id,'view','task',v_task.id) OR NOT public.space_action_allowed(v_task.space_id,'complete','task',v_task.id) THEN RAISE EXCEPTION 'Task completion not allowed' USING ERRCODE='42501'; END IF;
 IF v_task.status='completed' THEN RETURN true; END IF;
 IF v_task.status='cancelled' THEN RAISE EXCEPTION 'Cancelled task cannot be completed' USING ERRCODE='22023'; END IF;
 UPDATE public.shared_task SET status='completed',updated_at=now() WHERE id=v_task.id;
 RETURN true;
END $$;
ALTER FUNCTION public.complete_shared_task(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.complete_shared_task(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.complete_shared_task(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.revoke_space_member(p_space_id uuid,p_profile_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_actor uuid;
BEGIN
 SELECT p.id INTO v_actor FROM public.user_profile p JOIN public.space_member m ON m.profile_id=p.id WHERE p.auth_user_id=auth.uid() AND p.account_status='active' AND m.space_id=p_space_id AND m.status='active' AND m.role IN ('owner','admin');
 IF v_actor IS NULL OR p_profile_id=v_actor THEN RAISE EXCEPTION 'Member revocation not allowed' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_member WHERE space_id=p_space_id AND profile_id=p_profile_id AND role='owner' AND status='active') THEN RAISE EXCEPTION 'Transfer ownership before revoking owner' USING ERRCODE='22023'; END IF;
 UPDATE public.space_member SET status='revoked',revoked_at=now() WHERE space_id=p_space_id AND profile_id=p_profile_id AND status='active';
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id) VALUES(p_space_id,v_actor,'member.revoked','member',p_profile_id);
END $$;
ALTER FUNCTION public.revoke_space_member(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.revoke_space_member(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.revoke_space_member(uuid,uuid) TO authenticated;

-- Role changes are owner-only; an administrator cannot promote or replace the owner.
CREATE OR REPLACE FUNCTION public.set_space_member_role(p_space_id uuid,p_profile_id uuid,p_role text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_actor uuid; v_old text;
BEGIN
 SELECT p.id INTO v_actor FROM public.user_profile p JOIN public.space_member m ON m.profile_id=p.id
 WHERE p.auth_user_id=auth.uid() AND p.account_status='active' AND m.space_id=p_space_id AND m.status='active' AND m.role='owner';
 IF v_actor IS NULL OR v_actor=p_profile_id THEN RAISE EXCEPTION 'Only the owner may change another member role' USING ERRCODE='42501'; END IF;
 IF p_role IS NULL OR p_role NOT IN ('admin','editor','member','viewer') THEN RAISE EXCEPTION 'Invalid role' USING ERRCODE='22023'; END IF;
 SELECT role INTO v_old FROM public.space_member WHERE space_id=p_space_id AND profile_id=p_profile_id AND status='active' FOR UPDATE;
 IF NOT FOUND OR v_old='owner' THEN RAISE EXCEPTION 'Active non-owner member required' USING ERRCODE='42501'; END IF;
 IF v_old=p_role THEN RETURN; END IF;
 UPDATE public.space_member SET role=p_role WHERE space_id=p_space_id AND profile_id=p_profile_id;
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id,metadata)
 VALUES(p_space_id,v_actor,'member.role_changed','member',p_profile_id,jsonb_build_object('old_role',v_old,'new_role',p_role));
END $$;
ALTER FUNCTION public.set_space_member_role(uuid,uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_space_member_role(uuid,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_space_member_role(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_space_object_acl(p_space_id uuid,p_object_type text,p_object_id uuid,p_subject_profile_id uuid,p_action text,p_effect text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_actor uuid; v_id uuid;
BEGIN
 SELECT p.id INTO v_actor FROM public.user_profile p JOIN public.space_member m ON m.profile_id=p.id WHERE p.auth_user_id=auth.uid() AND p.account_status='active' AND m.space_id=p_space_id AND m.status='active' AND m.role IN ('owner','admin');
 IF v_actor IS NULL OR NOT EXISTS(SELECT 1 FROM public.space_member WHERE space_id=p_space_id AND profile_id=p_subject_profile_id AND status='active') THEN RAISE EXCEPTION 'ACL change not allowed' USING ERRCODE='42501'; END IF;
 IF p_action NOT IN ('view','create','edit','assign','comment','respond','complete','administer') OR p_effect NOT IN ('allow','deny') OR p_object_type NOT IN ('space','task','list','list_item','request','commitment') THEN RAISE EXCEPTION 'Invalid ACL entry' USING ERRCODE='22023'; END IF;
 IF p_object_type='space' AND p_object_id<>p_space_id THEN RAISE EXCEPTION 'ACL object does not belong to space' USING ERRCODE='22023'; END IF;
 IF p_object_type='task' AND NOT EXISTS(SELECT 1 FROM public.shared_task WHERE id=p_object_id AND space_id=p_space_id) THEN RAISE EXCEPTION 'ACL task does not belong to space' USING ERRCODE='22023'; END IF;
 IF p_object_type='list' AND NOT EXISTS(SELECT 1 FROM public.shared_list WHERE id=p_object_id AND space_id=p_space_id) THEN RAISE EXCEPTION 'ACL list does not belong to space' USING ERRCODE='22023'; END IF;
 IF p_object_type='list_item' AND NOT EXISTS(SELECT 1 FROM public.shared_list_item WHERE id=p_object_id AND space_id=p_space_id) THEN RAISE EXCEPTION 'ACL list item does not belong to space' USING ERRCODE='22023'; END IF;
 IF p_object_type='request' AND NOT EXISTS(SELECT 1 FROM public.space_request WHERE id=p_object_id AND space_id=p_space_id) THEN RAISE EXCEPTION 'ACL request does not belong to space' USING ERRCODE='22023'; END IF;
 IF p_object_type='commitment' AND NOT EXISTS(SELECT 1 FROM public.space_commitment WHERE id=p_object_id AND space_id=p_space_id) THEN RAISE EXCEPTION 'ACL commitment does not belong to space' USING ERRCODE='22023'; END IF;
 INSERT INTO public.space_object_acl(space_id,object_type,object_id,subject_profile_id,action,effect,granted_by_profile_id) VALUES(p_space_id,p_object_type,p_object_id,p_subject_profile_id,p_action,p_effect,v_actor)
 ON CONFLICT(space_id,object_type,object_id,subject_profile_id,action) DO UPDATE SET effect=EXCLUDED.effect,granted_by_profile_id=EXCLUDED.granted_by_profile_id RETURNING id INTO v_id;
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id,metadata) VALUES(p_space_id,v_actor,'acl.changed',p_object_type,p_object_id,jsonb_build_object('subject_profile_id',p_subject_profile_id,'permission',p_action,'effect',p_effect));
 RETURN v_id;
END $$;
ALTER FUNCTION public.set_space_object_acl(uuid,text,uuid,uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_space_object_acl(uuid,text,uuid,uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.set_space_object_acl(uuid,text,uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.audit_shared_space_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_space uuid; v_object uuid; v_actor uuid;
BEGIN
 IF TG_OP='DELETE' THEN v_space:=OLD.space_id; v_object:=OLD.id; ELSE v_space:=NEW.space_id; v_object:=NEW.id; END IF;
 SELECT id INTO v_actor FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Authenticated active profile required for shared-space changes' USING ERRCODE='42501'; END IF;
 INSERT INTO public.space_audit_event(space_id,actor_profile_id,action,object_type,object_id)
 VALUES(v_space,v_actor,'record.'||lower(TG_OP),TG_TABLE_NAME,v_object);
 IF TG_OP='DELETE' THEN RETURN OLD; ELSE RETURN NEW; END IF;
END $$;
ALTER FUNCTION private.audit_shared_space_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.audit_shared_space_change() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_space_comment_target()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE v_exists boolean:=false;
BEGIN
 IF NEW.object_type='task' THEN SELECT EXISTS(SELECT 1 FROM public.shared_task WHERE id=NEW.object_id AND space_id=NEW.space_id) INTO v_exists;
 ELSIF NEW.object_type='list' THEN SELECT EXISTS(SELECT 1 FROM public.shared_list WHERE id=NEW.object_id AND space_id=NEW.space_id) INTO v_exists;
 ELSIF NEW.object_type='list_item' THEN SELECT EXISTS(SELECT 1 FROM public.shared_list_item WHERE id=NEW.object_id AND space_id=NEW.space_id) INTO v_exists;
 ELSIF NEW.object_type='request' THEN SELECT EXISTS(SELECT 1 FROM public.space_request WHERE id=NEW.object_id AND space_id=NEW.space_id) INTO v_exists;
 END IF;
 IF NOT v_exists THEN RAISE EXCEPTION 'Comment target does not belong to this space' USING ERRCODE='23503'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_space_comment_target() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_space_comment_target() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_shared_space_timezone()
RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.time_zone) THEN
  RAISE EXCEPTION 'Unknown IANA timezone: %', NEW.time_zone USING ERRCODE='22023';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_shared_space_timezone() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_shared_space_timezone() FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.shared_space ENABLE ROW LEVEL SECURITY; ALTER TABLE public.space_member ENABLE ROW LEVEL SECURITY; ALTER TABLE public.space_invitation ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.space_object_acl ENABLE ROW LEVEL SECURITY; ALTER TABLE public.shared_task ENABLE ROW LEVEL SECURITY; ALTER TABLE public.shared_list ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shared_list_item ENABLE ROW LEVEL SECURITY; ALTER TABLE public.space_comment ENABLE ROW LEVEL SECURITY; ALTER TABLE public.space_request ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.space_commitment ENABLE ROW LEVEL SECURITY; ALTER TABLE public.space_audit_event ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.shared_space,public.space_member,public.space_invitation,public.space_object_acl,public.shared_task,public.shared_list,public.shared_list_item,public.space_comment,public.space_request,public.space_commitment,public.space_audit_event TO authenticated;
GRANT INSERT,UPDATE,DELETE ON public.shared_task,public.shared_list,public.shared_list_item,public.space_comment,public.space_request TO authenticated;
CREATE POLICY shared_space_select ON public.shared_space FOR SELECT TO authenticated USING(public.space_action_allowed(id,'view','space',id));
-- Only membership identifiers/roles are shared; private user_profile remains owner-only.
CREATE POLICY space_member_select ON public.space_member FOR SELECT TO authenticated USING(profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) OR public.space_action_allowed(space_id,'administer','space',space_id) OR (status='active' AND public.space_action_allowed(space_id,'view','space',space_id)));
-- Read invitations only when the authenticated account's actual email is verified.
CREATE FUNCTION public.space_invitation_matches_email(p_email text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT EXISTS(SELECT 1 FROM auth.users u JOIN public.user_profile p ON p.auth_user_id=u.id
 WHERE u.id=auth.uid() AND u.email_confirmed_at IS NOT NULL AND p.account_status='active'
 AND lower(btrim(u.email))=p_email)
$$;
ALTER FUNCTION public.space_invitation_matches_email(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.space_invitation_matches_email(text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.space_invitation_matches_email(text) TO authenticated;
CREATE POLICY space_invitation_select ON public.space_invitation FOR SELECT TO authenticated USING(public.space_invitation_matches_email(invitee_email) OR public.space_action_allowed(space_id,'administer','space',space_id));
CREATE POLICY space_acl_select ON public.space_object_acl FOR SELECT TO authenticated USING(public.space_action_allowed(space_id,'administer','space',space_id) OR (subject_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active') AND public.space_action_allowed(space_id,'view','space',space_id)));
CREATE POLICY shared_task_select ON public.shared_task FOR SELECT TO authenticated USING(public.space_action_allowed(space_id,'view','task',id));
CREATE POLICY shared_task_insert ON public.shared_task FOR INSERT TO authenticated WITH CHECK(created_by_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) AND public.space_action_allowed(space_id,'create','task',id) AND (assignee_profile_id IS NULL OR (public.space_action_allowed(space_id,'assign','task',id) AND EXISTS(SELECT 1 FROM public.space_member m WHERE m.space_id=shared_task.space_id AND m.profile_id=shared_task.assignee_profile_id AND m.status='active'))));
CREATE POLICY shared_task_update ON public.shared_task FOR UPDATE TO authenticated USING(public.space_action_allowed(space_id,'edit','task',id)) WITH CHECK(public.space_action_allowed(space_id,'edit','task',id) AND (assignee_profile_id IS NULL OR EXISTS(SELECT 1 FROM public.space_member m WHERE m.space_id=shared_task.space_id AND m.profile_id=shared_task.assignee_profile_id AND m.status='active')));
CREATE POLICY shared_task_delete ON public.shared_task FOR DELETE TO authenticated USING(public.space_action_allowed(space_id,'edit','task',id));
CREATE POLICY shared_list_select ON public.shared_list FOR SELECT TO authenticated USING(public.space_action_allowed(space_id,'view','list',id));
CREATE POLICY shared_list_insert ON public.shared_list FOR INSERT TO authenticated WITH CHECK(created_by_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) AND public.space_action_allowed(space_id,'create','list',id));
CREATE POLICY shared_list_update ON public.shared_list FOR UPDATE TO authenticated USING(public.space_action_allowed(space_id,'edit','list',id)) WITH CHECK(public.space_action_allowed(space_id,'edit','list',id));
CREATE POLICY shared_list_delete ON public.shared_list FOR DELETE TO authenticated USING(public.space_action_allowed(space_id,'edit','list',id));
CREATE POLICY shared_list_item_select ON public.shared_list_item FOR SELECT TO authenticated USING(EXISTS (SELECT 1 FROM public.shared_list parent WHERE parent.id=shared_list_item.list_id AND parent.space_id=shared_list_item.space_id) AND public.space_action_allowed(space_id,'view','list_item',id));
CREATE POLICY shared_list_item_insert ON public.shared_list_item FOR INSERT TO authenticated WITH CHECK(created_by_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) AND EXISTS (SELECT 1 FROM public.shared_list parent WHERE parent.id=shared_list_item.list_id AND parent.space_id=shared_list_item.space_id) AND public.space_action_allowed(space_id,'create','list_item',id));
CREATE POLICY shared_list_item_update ON public.shared_list_item FOR UPDATE TO authenticated USING(EXISTS (SELECT 1 FROM public.shared_list parent WHERE parent.id=shared_list_item.list_id AND parent.space_id=shared_list_item.space_id) AND public.space_action_allowed(space_id,'edit','list_item',id)) WITH CHECK(EXISTS (SELECT 1 FROM public.shared_list parent WHERE parent.id=shared_list_item.list_id AND parent.space_id=shared_list_item.space_id) AND public.space_action_allowed(space_id,'edit','list_item',id));
CREATE POLICY shared_list_item_delete ON public.shared_list_item FOR DELETE TO authenticated USING(EXISTS (SELECT 1 FROM public.shared_list parent WHERE parent.id=shared_list_item.list_id AND parent.space_id=shared_list_item.space_id) AND public.space_action_allowed(space_id,'edit','list_item',id));
CREATE POLICY space_comment_select ON public.space_comment FOR SELECT TO authenticated USING((object_type<>'request' OR EXISTS (SELECT 1 FROM public.space_request r WHERE r.id=space_comment.object_id AND r.space_id=space_comment.space_id)) AND (object_type<>'list_item' OR EXISTS (SELECT 1 FROM public.shared_list_item i WHERE i.id=space_comment.object_id AND i.space_id=space_comment.space_id)) AND public.space_action_allowed(space_id,'view',object_type,object_id) AND public.space_action_allowed(space_id,'view',object_type,object_id));
CREATE POLICY space_comment_insert ON public.space_comment FOR INSERT TO authenticated WITH CHECK(author_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) AND (object_type<>'request' OR EXISTS (SELECT 1 FROM public.space_request r WHERE r.id=space_comment.object_id AND r.space_id=space_comment.space_id)) AND (object_type<>'list_item' OR EXISTS (SELECT 1 FROM public.shared_list_item i WHERE i.id=space_comment.object_id AND i.space_id=space_comment.space_id)) AND public.space_action_allowed(space_id,'view',object_type,object_id) AND public.space_action_allowed(space_id,'comment',object_type,object_id));
CREATE POLICY space_request_select ON public.space_request FOR SELECT TO authenticated USING(
 public.space_action_allowed(space_id,'view','request',id) AND
 (requester_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid())
  OR recipient_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid())
  OR EXISTS(SELECT 1 FROM public.space_object_acl a JOIN public.user_profile p ON p.id=a.subject_profile_id
    WHERE a.space_id=space_request.space_id AND a.object_type='request' AND a.object_id=space_request.id AND a.action='view' AND a.effect='allow' AND p.auth_user_id=auth.uid())));
CREATE POLICY space_request_insert ON public.space_request FOR INSERT TO authenticated WITH CHECK(requester_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) AND (pending_with_profile_id IS NULL OR pending_with_profile_id=recipient_profile_id) AND public.space_action_allowed(space_id,'create','request',id) AND EXISTS(SELECT 1 FROM public.space_member m WHERE m.space_id=space_request.space_id AND m.profile_id=space_request.recipient_profile_id AND m.status='active'));
CREATE POLICY space_commitment_select ON public.space_commitment FOR SELECT TO authenticated USING(
 public.space_action_allowed(space_id,'view','commitment',id) AND
 (owner_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid())
  OR EXISTS(SELECT 1 FROM public.space_request r WHERE r.id=space_commitment.request_id AND
   (r.requester_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid()) OR r.recipient_profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=auth.uid())))
  OR EXISTS(SELECT 1 FROM public.space_object_acl a JOIN public.user_profile p ON p.id=a.subject_profile_id
   WHERE a.space_id=space_commitment.space_id AND a.object_type='commitment' AND a.object_id=space_commitment.id AND a.action='view' AND a.effect='allow' AND p.auth_user_id=auth.uid())));
CREATE POLICY space_audit_select ON public.space_audit_event FOR SELECT TO authenticated USING(public.space_action_allowed(space_id,'administer','space',space_id));
CREATE TRIGGER shared_space_touch BEFORE UPDATE ON public.shared_space FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE TRIGGER shared_task_touch BEFORE UPDATE ON public.shared_task FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE TRIGGER shared_list_touch BEFORE UPDATE ON public.shared_list FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE TRIGGER shared_list_item_touch BEFORE UPDATE ON public.shared_list_item FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE TRIGGER space_request_touch BEFORE UPDATE ON public.space_request FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE TRIGGER space_audit_immutable BEFORE UPDATE OR DELETE ON public.space_audit_event FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();
CREATE TRIGGER shared_task_audit AFTER INSERT OR UPDATE OR DELETE ON public.shared_task FOR EACH ROW EXECUTE FUNCTION private.audit_shared_space_change();
CREATE TRIGGER shared_list_audit AFTER INSERT OR UPDATE OR DELETE ON public.shared_list FOR EACH ROW EXECUTE FUNCTION private.audit_shared_space_change();
CREATE TRIGGER shared_list_item_audit AFTER INSERT OR UPDATE OR DELETE ON public.shared_list_item FOR EACH ROW EXECUTE FUNCTION private.audit_shared_space_change();
CREATE TRIGGER space_comment_audit AFTER INSERT ON public.space_comment FOR EACH ROW EXECUTE FUNCTION private.audit_shared_space_change();
CREATE TRIGGER space_comment_target BEFORE INSERT ON public.space_comment FOR EACH ROW EXECUTE FUNCTION private.validate_space_comment_target();
CREATE TRIGGER space_request_audit AFTER INSERT ON public.space_request FOR EACH ROW EXECUTE FUNCTION private.audit_shared_space_change();
CREATE TRIGGER shared_task_timezone BEFORE INSERT OR UPDATE OF time_zone ON public.shared_task FOR EACH ROW EXECUTE FUNCTION private.validate_shared_space_timezone();
CREATE TRIGGER space_request_timezone BEFORE INSERT OR UPDATE OF time_zone ON public.space_request FOR EACH ROW EXECUTE FUNCTION private.validate_shared_space_timezone();
CREATE TRIGGER space_commitment_timezone BEFORE INSERT OR UPDATE OF time_zone ON public.space_commitment FOR EACH ROW EXECUTE FUNCTION private.validate_shared_space_timezone();
REVOKE INSERT,UPDATE,DELETE ON public.shared_space,public.space_member,public.space_invitation,public.space_object_acl,public.space_commitment,public.space_audit_event FROM authenticated,anon,PUBLIC;
REVOKE ALL ON public.shared_space,public.space_member,public.space_invitation,public.space_object_acl,public.shared_task,public.shared_list,public.shared_list_item,public.space_comment,public.space_request,public.space_commitment,public.space_audit_event FROM anon,PUBLIC;
REVOKE INSERT,UPDATE,DELETE ON public.shared_task,public.shared_list,public.shared_list_item,public.space_comment,public.space_request FROM authenticated;
GRANT INSERT(id, space_id, title, description, assignee_profile_id, due_at, time_zone, created_by_profile_id), UPDATE(title,description,due_at,time_zone,status,archived_at) ON public.shared_task TO authenticated;
GRANT INSERT(id,space_id,title,created_by_profile_id), UPDATE(title,archived_at) ON public.shared_list TO authenticated;
GRANT INSERT(id,space_id,list_id,title,quantity,created_by_profile_id), UPDATE(title,quantity,status) ON public.shared_list_item TO authenticated;
GRANT INSERT(id,space_id,object_type,object_id,body,author_profile_id) ON public.space_comment TO authenticated;
GRANT INSERT(id,space_id,requester_profile_id,recipient_profile_id,title,context,proposed_at,time_zone) ON public.space_request TO authenticated;
