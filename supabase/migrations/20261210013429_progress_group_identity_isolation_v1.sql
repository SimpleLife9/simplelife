CREATE OR REPLACE VIEW public.progress_requirement_group_state WITH(security_invoker=true) AS
SELECT owner_user_id,dependent_node_id,CASE WHEN alternative_group IS NULL THEN (CASE WHEN prerequisite_node_id IS NULL THEN 'condition:' ELSE 'id:' END)||id::text ELSE 'group:'||alternative_group END group_key,
 CASE WHEN bool_or(condition_state='satisfied') THEN 'satisfied' WHEN bool_or(condition_state='review') THEN 'review' ELSE 'pending' END group_state
FROM public.progress_requirement_state WHERE status='confirmed'
GROUP BY owner_user_id,dependent_node_id,CASE WHEN alternative_group IS NULL THEN (CASE WHEN prerequisite_node_id IS NULL THEN 'condition:' ELSE 'id:' END)||id::text ELSE 'group:'||alternative_group END;
REVOKE ALL ON public.progress_requirement_group_state FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_requirement_group_state TO authenticated;
CREATE OR REPLACE FUNCTION private.guard_task_progress_start() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.status='in_progress' AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
 INSERT INTO private.progress_graph_guard(owner_user_id) VALUES(NEW.owner_user_id) ON CONFLICT(owner_user_id) DO UPDATE SET version=private.progress_graph_guard.version+1;
 IF EXISTS(SELECT 1 FROM public.progress_requirement_group_state WHERE owner_user_id=NEW.owner_user_id AND dependent_node_id=NEW.id AND group_state<>'satisfied') THEN RAISE EXCEPTION 'Hay requisitos confirmados pendientes o por revisar' USING ERRCODE='23514';END IF;
 END IF;RETURN NEW;
END $f$;
DROP TRIGGER task_progress_start_guard ON public.task;
CREATE TRIGGER task_progress_start_guard BEFORE INSERT OR UPDATE OF status ON public.task FOR EACH ROW EXECUTE FUNCTION private.guard_task_progress_start();