-- Planner execution journal: explicit owner-authorized transition with idempotent receipt.
CREATE TABLE public.planner_execution_event (
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 task_id uuid NOT NULL,
 expected_updated_at timestamptz NOT NULL,
 resulting_updated_at timestamptz NOT NULL,
 action text NOT NULL CHECK (action IN ('start','pause','complete','partial','block','cancel')),
 previous_status text NOT NULL,
 resulting_status text NOT NULL,
 note text CHECK (note IS NULL OR char_length(note)<=1000),
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(task_id,owner_user_id) REFERENCES public.task(id,owner_user_id) ON DELETE CASCADE
);
CREATE INDEX planner_execution_owner_time_idx ON public.planner_execution_event(owner_user_id,occurred_at);
ALTER TABLE public.planner_execution_event ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.planner_execution_event FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.planner_execution_event TO authenticated;
CREATE POLICY planner_execution_read_self ON public.planner_execution_event FOR SELECT TO authenticated
 USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid())));
CREATE FUNCTION public.record_planner_execution(p_event_id uuid,p_task_id uuid,p_expected_updated_at timestamptz,p_action text,p_note text DEFAULT NULL)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 v_owner uuid;
 v_task public.task%ROWTYPE;
 v_prior public.planner_execution_event%ROWTYPE;
 v_status text;
 v_outcome text;
 v_result_at timestamptz;
 v_now timestamptz := clock_timestamp();
 v_note text := nullif(btrim(p_note),'');
BEGIN
 SELECT id INTO v_owner FROM public.user_profile WHERE auth_user_id=auth.uid() AND account_status='active';
 IF v_owner IS NULL THEN RAISE EXCEPTION 'Active profile required' USING ERRCODE='42501'; END IF;
 IF p_event_id IS NULL OR (get_byte(uuid_send(p_event_id),6)>>4)<>7 OR (get_byte(uuid_send(p_event_id),8)&192)<>128
   OR p_task_id IS NULL OR p_expected_updated_at IS NULL OR p_action IS NULL
   OR p_action NOT IN ('start','pause','complete','partial','block','cancel') OR char_length(v_note)>1000
 THEN RAISE EXCEPTION 'Invalid execution intent' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_prior FROM public.planner_execution_event WHERE id=p_event_id AND owner_user_id=v_owner;
 IF FOUND THEN
   IF v_prior.task_id=p_task_id AND v_prior.expected_updated_at=p_expected_updated_at AND v_prior.action=p_action AND v_prior.note IS NOT DISTINCT FROM v_note THEN RETURN p_event_id; END IF;
   RAISE EXCEPTION 'Idempotency key reused with different input' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_task FROM public.task WHERE id=p_task_id AND owner_user_id=v_owner FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Task unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_prior FROM public.planner_execution_event WHERE id=p_event_id AND owner_user_id=v_owner;
 IF FOUND THEN
   IF v_prior.task_id=p_task_id AND v_prior.expected_updated_at=p_expected_updated_at AND v_prior.action=p_action AND v_prior.note IS NOT DISTINCT FROM v_note THEN RETURN p_event_id; END IF;
   RAISE EXCEPTION 'Idempotency key reused with different input' USING ERRCODE='22023';
 END IF;
 IF v_task.updated_at IS DISTINCT FROM p_expected_updated_at OR v_task.archived_at IS NOT NULL OR v_task.deleted_at IS NOT NULL THEN RAISE EXCEPTION 'Task changed' USING ERRCODE='40001'; END IF;
 IF NOT (CASE WHEN p_action='start' THEN v_task.status='todo'
      WHEN p_action IN ('pause','partial') THEN v_task.status='in_progress'
      ELSE v_task.status IN ('todo','in_progress') END)
 THEN RAISE EXCEPTION 'Invalid transition' USING ERRCODE='22023'; END IF;
 v_status:=CASE p_action WHEN 'start' THEN 'in_progress' WHEN 'pause' THEN 'todo' WHEN 'partial' THEN 'todo' WHEN 'block' THEN 'blocked' WHEN 'complete' THEN 'completed' ELSE 'cancelled' END;
 v_outcome:=CASE p_action WHEN 'complete' THEN 'complete' WHEN 'partial' THEN 'partial_progress' WHEN 'block' THEN 'blocked' WHEN 'cancel' THEN 'no_longer_applicable' ELSE v_task.completion_outcome END;
 UPDATE public.task SET status=v_status,completion_outcome=v_outcome,completed_at=CASE WHEN p_action='complete' THEN v_now ELSE NULL END WHERE id=p_task_id AND owner_user_id=v_owner RETURNING updated_at INTO v_result_at;
 INSERT INTO public.planner_execution_event(id,owner_user_id,task_id,expected_updated_at,resulting_updated_at,action,previous_status,resulting_status,note,occurred_at)
 VALUES(p_event_id,v_owner,p_task_id,p_expected_updated_at,v_result_at,p_action,v_task.status,v_status,v_note,v_now);
 RETURN p_event_id;
END;
$$;
REVOKE ALL ON FUNCTION public.record_planner_execution(uuid,uuid,timestamptz,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_planner_execution(uuid,uuid,timestamptz,text,text) TO authenticated;
