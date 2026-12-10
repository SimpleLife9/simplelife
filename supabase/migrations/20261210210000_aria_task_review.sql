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
