-- Optional local ARIA tool. Every run serializes against revocation for this profile.
CREATE TABLE public.aria_task_review_permission (
  owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
  enabled boolean NOT NULL DEFAULT false
);
CREATE TABLE public.aria_task_review_receipt (
  owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
  request_id uuid NOT NULL CHECK ((get_byte(uuid_send(request_id),6)>>4)=7 AND (get_byte(uuid_send(request_id),8)&192)=128),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  blocked_count bigint NOT NULL CHECK (blocked_count >= 0),
  PRIMARY KEY (owner_user_id, request_id)
);
ALTER TABLE public.aria_task_review_permission ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.aria_task_review_receipt ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.aria_task_review_permission, public.aria_task_review_receipt FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.aria_task_review_permission, public.aria_task_review_receipt TO authenticated;
GRANT INSERT(owner_user_id, enabled), UPDATE(enabled) ON public.aria_task_review_permission TO authenticated;
CREATE POLICY aria_task_review_owner ON public.aria_task_review_permission TO authenticated
  USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'))
  WITH CHECK (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY aria_task_review_history ON public.aria_task_review_receipt FOR SELECT TO authenticated
  USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));

CREATE FUNCTION public.aria_set_task_review(p_owner uuid,p_enabled boolean) RETURNS void
LANGUAGE sql SECURITY INVOKER SET search_path = pg_catalog AS $set$
  INSERT INTO public.aria_task_review_permission(owner_user_id,enabled) VALUES(p_owner,p_enabled)
    ON CONFLICT(owner_user_id) DO UPDATE SET enabled=excluded.enabled;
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
