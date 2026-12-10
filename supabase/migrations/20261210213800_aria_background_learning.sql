-- SL-10: separate explicit server-side consent; no scheduler is installed by this migration.
ALTER TABLE public.aria_task_review_permission
  ADD COLUMN background_review boolean NOT NULL DEFAULT false,
  ADD COLUMN suggest_reminder boolean NOT NULL DEFAULT true,
  ADD CONSTRAINT aria_background_review_enabled CHECK (enabled OR NOT background_review);
GRANT UPDATE(background_review) ON public.aria_task_review_permission TO authenticated;
ALTER TABLE public.aria_task_review_receipt
  ADD COLUMN background_run boolean NOT NULL DEFAULT false,
  ADD COLUMN feedback_suggest_reminder boolean,
  ADD COLUMN feedback_at timestamptz,
  ADD CONSTRAINT aria_background_receipt_daily CHECK (NOT background_run OR review_day IS NOT NULL),
  ADD CONSTRAINT aria_feedback_consistent CHECK ((feedback_suggest_reminder IS NULL)=(feedback_at IS NULL));
CREATE OR REPLACE FUNCTION public.aria_set_task_review(p_owner uuid,p_enabled boolean) RETURNS void
LANGUAGE sql SECURITY INVOKER SET search_path=pg_catalog AS $set$
  INSERT INTO public.aria_task_review_permission(owner_user_id,enabled) VALUES(p_owner,p_enabled)
    ON CONFLICT(owner_user_id) DO UPDATE SET enabled=excluded.enabled,
      daily_review=(excluded.enabled AND aria_task_review_permission.daily_review),
      background_review=(excluded.enabled AND aria_task_review_permission.background_review);
$set$;
CREATE OR REPLACE FUNCTION public.aria_record_review_feedback(p_owner uuid,p_request_id uuid,p_suggest_reminder boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $feedback$
DECLARE previous boolean;
BEGIN
  IF p_suggest_reminder IS NULL THEN RAISE EXCEPTION 'Feedback required' USING ERRCODE='22023'; END IF;
  PERFORM 1 FROM public.user_profile p JOIN public.aria_task_review_permission g ON g.owner_user_id=p.id
    WHERE p.id=p_owner AND p.auth_user_id=auth.uid() AND p.account_status='active' AND g.enabled
    FOR UPDATE OF g FOR SHARE OF p;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review permission required' USING ERRCODE='42501'; END IF;
  SELECT feedback_suggest_reminder INTO previous FROM public.aria_task_review_receipt
    WHERE owner_user_id=p_owner AND request_id=p_request_id AND blocked_count>0 AND review_day IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Manual review required' USING ERRCODE='22023'; END IF;
  IF previous IS NOT NULL THEN
    IF previous<>p_suggest_reminder THEN RAISE EXCEPTION 'Feedback already confirmed' USING ERRCODE='22023'; END IF;
    RETURN previous;
  END IF;
  UPDATE public.aria_task_review_receipt SET feedback_suggest_reminder=p_suggest_reminder,feedback_at=clock_timestamp()
    WHERE owner_user_id=p_owner AND request_id=p_request_id;
  UPDATE public.aria_task_review_permission SET suggest_reminder=p_suggest_reminder WHERE owner_user_id=p_owner;
  RETURN p_suggest_reminder;
END $feedback$;
REVOKE ALL ON FUNCTION public.aria_record_review_feedback(uuid,uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_record_review_feedback(uuid,uuid,boolean) TO authenticated;
-- Only the database scheduler/administrator may call this bounded batch. No model or external request.
CREATE FUNCTION private.aria_background_review_batch(p_limit integer DEFAULT 50) RETURNS integer
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $batch$
DECLARE target record; run_day date:=(statement_timestamp() AT TIME ZONE 'UTC')::date;
  total bigint; count_done integer:=0; random_hex text; request uuid;
BEGIN
  IF p_limit IS NULL OR p_limit<1 OR p_limit>50 THEN RAISE EXCEPTION 'Invalid batch limit' USING ERRCODE='22023'; END IF;
  FOR target IN
    SELECT g.owner_user_id FROM public.aria_task_review_permission g JOIN public.user_profile p ON p.id=g.owner_user_id
    WHERE g.enabled AND g.background_review AND p.account_status='active'
      AND NOT EXISTS(SELECT 1 FROM public.aria_task_review_receipt r WHERE r.owner_user_id=g.owner_user_id AND r.review_day=run_day)
    ORDER BY g.owner_user_id LIMIT p_limit FOR UPDATE OF g SKIP LOCKED FOR SHARE OF p SKIP LOCKED
  LOOP
    -- Consent and active profile remain locked until the receipt is committed.
    SELECT count(*) INTO total FROM public.task WHERE owner_user_id=target.owner_user_id AND status='blocked'
      AND deleted_at IS NULL AND archived_at IS NULL;
    random_hex:=encode(extensions.gen_random_bytes(16),'hex');
    request:=(lpad(to_hex(floor(extract(epoch FROM clock_timestamp())*1000)::bigint),12,'0')||
      '7'||substr(random_hex,14,3)||'8'||substr(random_hex,18,15))::uuid;
    INSERT INTO public.aria_task_review_receipt(owner_user_id,request_id,blocked_count,review_day,background_run)
      VALUES(target.owner_user_id,request,total,run_day,true)
      ON CONFLICT(owner_user_id,review_day) DO NOTHING;
    IF FOUND THEN count_done:=count_done+1; END IF;
  END LOOP;
  RETURN count_done;
END $batch$;
REVOKE ALL ON FUNCTION private.aria_background_review_batch(integer) FROM PUBLIC,anon,authenticated,service_role;
