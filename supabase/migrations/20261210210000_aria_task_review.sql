-- Optional local ARIA tool. Every run serializes against revocation for this profile.
CREATE TABLE public.aria_task_review_permission (
  owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
  enabled boolean NOT NULL DEFAULT false,
  daily_review boolean NOT NULL DEFAULT false,
  CHECK (enabled OR NOT daily_review)
);
CREATE TABLE public.aria_task_review_receipt (
  owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
  request_id uuid NOT NULL CHECK ((get_byte(uuid_send(request_id),6)>>4)=7 AND (get_byte(uuid_send(request_id),8)&192)=128),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  blocked_count bigint NOT NULL CHECK (blocked_count >= 0),
  review_day date,
  approved_reminder_at timestamptz,
  PRIMARY KEY (owner_user_id, request_id),
  UNIQUE(owner_user_id,review_day)
);
ALTER TABLE public.aria_task_review_permission ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.aria_task_review_receipt ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.aria_task_review_permission, public.aria_task_review_receipt FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.aria_task_review_permission, public.aria_task_review_receipt TO authenticated;
GRANT INSERT(owner_user_id, enabled), UPDATE(enabled,daily_review) ON public.aria_task_review_permission TO authenticated;
CREATE POLICY aria_task_review_owner ON public.aria_task_review_permission TO authenticated
  USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'))
  WITH CHECK (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY aria_task_review_history ON public.aria_task_review_receipt FOR SELECT TO authenticated
  USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));

CREATE FUNCTION public.aria_set_task_review(p_owner uuid,p_enabled boolean) RETURNS void
LANGUAGE sql SECURITY INVOKER SET search_path = pg_catalog AS $set$
  INSERT INTO public.aria_task_review_permission(owner_user_id,enabled) VALUES(p_owner,p_enabled)
    ON CONFLICT(owner_user_id) DO UPDATE SET enabled=excluded.enabled,
      daily_review=(excluded.enabled AND aria_task_review_permission.daily_review);
$set$;
REVOKE ALL ON FUNCTION public.aria_set_task_review(uuid,boolean) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.aria_set_task_review(uuid,boolean) TO authenticated;

CREATE FUNCTION public.aria_review_blocked_tasks(p_owner uuid,p_request_id uuid) RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $fn$
DECLARE
  owner_id uuid;
  total bigint;
BEGIN
  SELECT p.id INTO owner_id FROM public.user_profile p
    JOIN public.aria_task_review_permission g ON g.owner_user_id=p.id
    WHERE p.id=p_owner AND p.auth_user_id=auth.uid() AND p.account_status='active' AND g.enabled
    FOR UPDATE OF g FOR SHARE OF p;
  IF owner_id IS NULL THEN
    RAISE EXCEPTION 'Task review permission required' USING ERRCODE='42501';
  END IF;
  SELECT blocked_count INTO total FROM public.aria_task_review_receipt
    WHERE owner_user_id=owner_id AND request_id=p_request_id;
  IF FOUND THEN RETURN total; END IF;
  SELECT count(*) INTO total FROM public.task
    WHERE owner_user_id=owner_id AND status='blocked' AND deleted_at IS NULL AND archived_at IS NULL;
  INSERT INTO public.aria_task_review_receipt(owner_user_id, request_id, blocked_count)
    VALUES(owner_id,p_request_id,total);
  RETURN total;
END
$fn$;
REVOKE ALL ON FUNCTION public.aria_review_blocked_tasks(uuid,uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.aria_review_blocked_tasks(uuid,uuid) TO authenticated;

CREATE FUNCTION public.aria_daily_task_review(p_owner uuid,p_request_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $daily$
DECLARE
  today_utc date := (statement_timestamp() AT TIME ZONE 'UTC')::date;
BEGIN
  PERFORM 1 FROM public.user_profile p JOIN public.aria_task_review_permission g ON g.owner_user_id=p.id
    WHERE p.id=p_owner AND p.auth_user_id=auth.uid() AND p.account_status='active'
    AND g.enabled AND g.daily_review FOR UPDATE OF g FOR SHARE OF p;
  IF NOT FOUND THEN RETURN; END IF;
  IF EXISTS(SELECT 1 FROM public.aria_task_review_receipt WHERE owner_user_id=p_owner
    AND (review_day=today_utc OR request_id=p_request_id)) THEN RETURN; END IF;
  PERFORM public.aria_review_blocked_tasks(p_owner,p_request_id);
  UPDATE public.aria_task_review_receipt SET review_day=today_utc WHERE owner_user_id=p_owner AND request_id=p_request_id;
END
$daily$;
REVOKE ALL ON FUNCTION public.aria_daily_task_review(uuid,uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.aria_daily_task_review(uuid,uuid) TO authenticated;

-- Approval creates exactly one private reminder for the reviewed proposal.
CREATE FUNCTION public.aria_approve_review_reminder(p_owner uuid,p_request_id uuid,p_when timestamptz)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $approve$
DECLARE
  approved_at timestamptz;
BEGIN
  PERFORM 1 FROM public.user_profile p JOIN public.aria_task_review_permission g ON g.owner_user_id=p.id
    WHERE p.id=p_owner AND p.auth_user_id=auth.uid() AND p.account_status='active' AND g.enabled
    FOR UPDATE OF g FOR SHARE OF p;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review permission required' USING ERRCODE='42501'; END IF;
  SELECT approved_reminder_at INTO approved_at FROM public.aria_task_review_receipt
    WHERE owner_user_id=p_owner AND request_id=p_request_id AND blocked_count>0 AND review_day IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Manual review with blocked tasks required' USING ERRCODE='22023'; END IF;
  IF approved_at IS NOT NULL AND approved_at=p_when THEN RETURN; END IF;
  IF approved_at IS NOT NULL OR p_when IS NULL OR NOT isfinite(p_when) OR p_when<=clock_timestamp()
    THEN RAISE EXCEPTION 'Invalid or conflicting reminder time' USING ERRCODE='22023'; END IF;
  INSERT INTO public.focus_reminder(id,owner_user_id,title,kind,local_start,time_zone,recurrence)
    VALUES(p_request_id,p_owner,'Revisar tareas bloqueadas','reminder',p_when AT TIME ZONE 'UTC','UTC','once');
  UPDATE public.aria_task_review_receipt SET approved_reminder_at=p_when
    WHERE owner_user_id=p_owner AND request_id=p_request_id;
END
$approve$;
REVOKE ALL ON FUNCTION public.aria_approve_review_reminder(uuid,uuid,timestamptz) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.aria_approve_review_reminder(uuid,uuid,timestamptz) TO authenticated;

-- Isolated context transport. Disabled by default in every deployment.
CREATE TABLE private.aria_dev_context_config(id boolean PRIMARY KEY CHECK(id),enabled boolean NOT NULL DEFAULT false);
INSERT INTO private.aria_dev_context_config VALUES(true,false);
CREATE TABLE private.aria_dev_context_ticket(
  ticket_hash bytea PRIMARY KEY CHECK(octet_length(ticket_hash)=32),
  owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
  scope text NOT NULL CHECK(scope IN ('tasks','goals','areas','projects','habits')),
  issued_at timestamptz NOT NULL,expires_at timestamptz NOT NULL CHECK(expires_at>issued_at),
  redeemed_at timestamptz,revoked_at timestamptz
);
CREATE INDEX aria_dev_context_ticket_owner_time ON private.aria_dev_context_ticket(owner_user_id,issued_at);
ALTER TABLE private.aria_dev_context_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.aria_dev_context_ticket ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.aria_dev_context_config,private.aria_dev_context_ticket FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.aria_dev_issue_context_ticket(p_scope text) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $issue$
DECLARE owner_id uuid; ticket text; issued timestamptz;
BEGIN
  IF p_scope IS NULL OR p_scope NOT IN ('tasks','goals','areas','projects','habits') THEN
    RAISE EXCEPTION 'Unsupported scope' USING ERRCODE='22023'; END IF;
  PERFORM 1 FROM private.aria_dev_context_config WHERE id AND enabled FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DEV context disabled' USING ERRCODE='42501'; END IF;
  SELECT id INTO owner_id FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active' FOR SHARE;
  IF owner_id IS NULL THEN RAISE EXCEPTION 'Active owner required' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('sl:aria-dev:'||owner_id::text,0));
  issued:=clock_timestamp();
  DELETE FROM private.aria_dev_context_ticket WHERE ticket_hash IN
    (SELECT ticket_hash FROM private.aria_dev_context_ticket WHERE expires_at<issued-interval '1 hour' LIMIT 100 FOR UPDATE SKIP LOCKED);
  IF (SELECT count(*) FROM private.aria_dev_context_ticket WHERE owner_user_id=owner_id AND issued_at>=issued-interval '10 minutes')>=20
    THEN RAISE EXCEPTION 'DEV context request limit' USING ERRCODE='54000'; END IF;
  ticket:=encode(extensions.gen_random_bytes(32),'hex');
  INSERT INTO private.aria_dev_context_ticket(ticket_hash,owner_user_id,scope,issued_at,expires_at)
    VALUES(extensions.digest(ticket,'sha256'),owner_id,p_scope,issued,issued+interval '90 seconds');
  RETURN ticket;
END $issue$;
REVOKE ALL ON FUNCTION public.aria_dev_issue_context_ticket(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_dev_issue_context_ticket(text) TO authenticated;

CREATE FUNCTION public.aria_dev_revoke_context_tickets() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $revoke$
DECLARE owner_id uuid; affected integer;
BEGIN
  SELECT id INTO owner_id FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active' FOR SHARE;
  IF owner_id IS NULL THEN RAISE EXCEPTION 'Active owner required' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('sl:aria-dev:'||owner_id::text,0));
  UPDATE private.aria_dev_context_ticket SET revoked_at=clock_timestamp()
    WHERE owner_user_id=owner_id AND redeemed_at IS NULL AND revoked_at IS NULL AND expires_at>clock_timestamp();
  GET DIAGNOSTICS affected=ROW_COUNT;
  RETURN affected;
END $revoke$;
REVOKE ALL ON FUNCTION public.aria_dev_revoke_context_tickets() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_dev_revoke_context_tickets() TO authenticated;

-- Anonymous callers can only redeem an unexpired, unrevoked, one-use
-- 256-bit capability. No owner, arbitrary filters, prompts or content.
CREATE FUNCTION public.aria_dev_redeem_context_ticket(p_ticket text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $redeem$
DECLARE owner_id uuid; selected_scope text; hashed bytea; total integer;
BEGIN
  IF p_ticket IS NULL OR length(p_ticket)<>64 OR p_ticket !~ '^[0-9a-f]{64}$'
    THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM private.aria_dev_context_config WHERE id AND enabled FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DEV context disabled' USING ERRCODE='42501'; END IF;
  hashed:=extensions.digest(p_ticket,'sha256');
  SELECT owner_user_id INTO owner_id FROM private.aria_dev_context_ticket WHERE ticket_hash=hashed;
  IF owner_id IS NULL THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.user_profile WHERE id=owner_id AND account_status='active' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('sl:aria-dev:'||owner_id::text,0));
  UPDATE private.aria_dev_context_ticket SET redeemed_at=clock_timestamp()
    WHERE ticket_hash=hashed AND owner_user_id=owner_id AND redeemed_at IS NULL AND revoked_at IS NULL
      AND expires_at>clock_timestamp() RETURNING scope INTO selected_scope;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  CASE selected_scope
    WHEN 'tasks' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.task WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL AND status IN ('todo','in_progress','blocked') LIMIT 101) AS items;
    WHEN 'goals' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.goal WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL AND status='active' LIMIT 101) AS items;
    WHEN 'areas' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.life_area WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) AS items;
    WHEN 'projects' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.project WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) AS items;
    WHEN 'habits' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.habit WHERE owner_user_id=owner_id AND status='active' LIMIT 101) AS items;
    ELSE RAISE EXCEPTION 'Invalid scope' USING ERRCODE='42501';
  END CASE;
  RETURN jsonb_build_object('scope',selected_scope,'count',least(total,100),'truncated',total>100);
END $redeem$;
REVOKE ALL ON FUNCTION public.aria_dev_redeem_context_ticket(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_dev_redeem_context_ticket(text) TO anon;
