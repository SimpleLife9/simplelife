-- SL-05: keep source navigation and enforce confirmed prerequisites before starting a task.
CREATE OR REPLACE VIEW public.progress_node_detail WITH(security_invoker=true) AS
SELECT n.id,n.owner_user_id,n.entity_type,g.title,g.status,(g.deleted_at IS NOT NULL OR g.archived_at IS NOT NULL) unavailable,(g.status='completed') satisfied,NULL::uuid AS parent_id
FROM public.progress_node n JOIN public.goal g ON g.id=n.id AND n.entity_type='goal'
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,s.title,s.status,(s.deleted_at IS NOT NULL OR s.archived_at IS NOT NULL OR g.deleted_at IS NOT NULL OR g.archived_at IS NOT NULL),(s.status='completed'),s.goal_id FROM public.progress_node n JOIN public.subgoal s ON s.id=n.id AND n.entity_type='subgoal' JOIN public.goal g ON g.id=s.goal_id
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,p.name,p.status,(p.deleted_at IS NOT NULL OR p.archived_at IS NOT NULL),(p.status='completed'),NULL::uuid FROM public.progress_node n JOIN public.project p ON p.id=n.id AND n.entity_type='project'
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,m.title,m.status,(p.deleted_at IS NOT NULL OR p.archived_at IS NOT NULL),(m.status='achieved'),m.project_id FROM public.progress_node n JOIN public.project_milestone m ON m.id=n.id AND n.entity_type='milestone' JOIN public.project p ON p.id=m.project_id
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,t.action,t.status,(t.deleted_at IS NOT NULL OR t.archived_at IS NOT NULL),(t.status='completed' AND t.completion_outcome='complete'),NULL::uuid FROM public.progress_node n JOIN public.task t ON t.id=n.id AND n.entity_type='task';
REVOKE ALL ON public.progress_node_detail FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_node_detail TO authenticated;

CREATE OR REPLACE FUNCTION private.validate_progress_dependency() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF current_setting('role',true)='authenticated' AND NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=NEW.owner_user_id AND auth_user_id=auth.uid() AND account_status='active') THEN RAISE EXCEPTION 'Progress owner unavailable' USING ERRCODE='42501'; END IF;
 IF TG_OP='UPDATE' THEN
  IF (NEW.id,NEW.owner_user_id,NEW.dependent_node_id,NEW.prerequisite_node_id,NEW.dependency_type) IS DISTINCT FROM (OLD.id,OLD.owner_user_id,OLD.dependent_node_id,OLD.prerequisite_node_id,OLD.dependency_type) THEN RAISE EXCEPTION 'Dependency identity immutable' USING ERRCODE='22023';END IF;
  NEW.revision:=OLD.revision+1;NEW.updated_at:=clock_timestamp();
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.progress_node WHERE id=NEW.dependent_node_id AND owner_user_id=NEW.owner_user_id) OR NOT EXISTS(SELECT 1 FROM public.progress_node WHERE id=NEW.prerequisite_node_id AND owner_user_id=NEW.owner_user_id) THEN RAISE EXCEPTION 'Progress endpoint unavailable' USING ERRCODE='42501'; END IF;
 INSERT INTO private.progress_graph_guard(owner_user_id) VALUES(NEW.owner_user_id) ON CONFLICT(owner_user_id) DO UPDATE SET version=private.progress_graph_guard.version+1;
 IF NEW.status IN('suggested','confirmed') AND EXISTS(
  WITH RECURSIVE ancestors(id) AS (
   SELECT NEW.prerequisite_node_id
   UNION
   SELECT d.prerequisite_node_id FROM public.progress_dependency d JOIN ancestors a ON a.id=d.dependent_node_id WHERE d.owner_user_id=NEW.owner_user_id AND d.status IN('suggested','confirmed') AND d.id<>NEW.id
  ) SELECT 1 FROM ancestors WHERE id=NEW.dependent_node_id
 ) THEN RAISE EXCEPTION 'Circular progress dependency' USING ERRCODE='23514';END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_progress_dependency() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.guard_task_progress_start() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.status='in_progress' AND OLD.status IS DISTINCT FROM NEW.status THEN
  INSERT INTO private.progress_graph_guard(owner_user_id) VALUES(NEW.owner_user_id) ON CONFLICT(owner_user_id) DO UPDATE SET version=private.progress_graph_guard.version+1;
  IF EXISTS(
   SELECT 1 FROM public.progress_dependency d LEFT JOIN public.progress_node_detail p ON p.id=d.prerequisite_node_id AND p.owner_user_id=d.owner_user_id
   WHERE d.owner_user_id=NEW.owner_user_id AND d.dependent_node_id=NEW.id AND d.status='confirmed'
   AND (p.id IS NULL OR p.unavailable OR p.status='cancelled' OR p.satisfied IS NOT TRUE)
  ) THEN RAISE EXCEPTION 'Hay requisitos confirmados pendientes o por revisar' USING ERRCODE='23514';END IF;
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.guard_task_progress_start() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER task_progress_start_guard BEFORE UPDATE OF status ON public.task FOR EACH ROW EXECUTE FUNCTION private.guard_task_progress_start();
