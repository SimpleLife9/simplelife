-- Explicit atomic boundary for Supabase CLI migration up; same DDL already applied atomically in DEV.
BEGIN;
-- SL-05: stable identity, owner-scoped dependencies and serialized cycle validation.
CREATE TABLE public.progress_node(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE RESTRICT,
 entity_type text NOT NULL CHECK(entity_type IN('goal','subgoal','project','milestone','task')),
 UNIQUE(id,owner_user_id)
);
CREATE TABLE private.progress_graph_guard(
 owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
 version bigint NOT NULL DEFAULT 0
);
REVOKE ALL ON private.progress_graph_guard FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE public.progress_dependency(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 dependent_node_id uuid NOT NULL,
 prerequisite_node_id uuid NOT NULL,
 dependency_type text NOT NULL DEFAULT 'prerequisite' CHECK(dependency_type='prerequisite'),
 status text NOT NULL DEFAULT 'suggested' CHECK(status IN('suggested','confirmed','rejected','withdrawn')),
 rationale text NOT NULL CHECK(char_length(btrim(rationale)) BETWEEN 1 AND 2000),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 revision integer NOT NULL DEFAULT 1 CHECK(revision>=1),
 CHECK(dependent_node_id<>prerequisite_node_id),
 UNIQUE(dependent_node_id,prerequisite_node_id,dependency_type),
 FOREIGN KEY(dependent_node_id,owner_user_id) REFERENCES public.progress_node(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(prerequisite_node_id,owner_user_id) REFERENCES public.progress_node(id,owner_user_id) ON DELETE CASCADE
);
CREATE INDEX progress_dependency_reverse_idx ON public.progress_dependency(owner_user_id,prerequisite_node_id);
CREATE INDEX progress_dependency_forward_idx ON public.progress_dependency(owner_user_id,dependent_node_id);
CREATE TABLE public.progress_dependency_history(
 dependency_id uuid NOT NULL,
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 revision integer NOT NULL,
 dependent_node_id uuid NOT NULL,
 prerequisite_node_id uuid NOT NULL,
 status text NOT NULL,
 changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(dependency_id,revision)
);
CREATE INDEX progress_history_owner_idx ON public.progress_dependency_history(owner_user_id);
ALTER TABLE public.progress_node ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.progress_node FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_node TO authenticated;
CREATE POLICY progress_node_read ON public.progress_node FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.progress_dependency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.progress_dependency FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_dependency TO authenticated;
CREATE POLICY progress_dependency_read ON public.progress_dependency FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.progress_dependency_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.progress_dependency_history FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_dependency_history TO authenticated;
CREATE POLICY progress_dependency_history_read ON public.progress_dependency_history FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale),UPDATE(status,rationale) ON public.progress_dependency TO authenticated;
CREATE POLICY progress_dependency_create ON public.progress_dependency FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY progress_dependency_update ON public.progress_dependency FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
-- Lock source tables during identity backfill and trigger installation.
LOCK TABLE public.goal,public.subgoal,public.project,public.project_milestone,public.task IN SHARE ROW EXCLUSIVE MODE;
INSERT INTO public.progress_node(id,owner_user_id,entity_type)
SELECT id,owner_user_id,'goal' FROM public.goal
UNION ALL SELECT s.id,g.owner_user_id,'subgoal' FROM public.subgoal s JOIN public.goal g ON g.id=s.goal_id
UNION ALL SELECT id,owner_user_id,'project' FROM public.project
UNION ALL SELECT id,owner_user_id,'milestone' FROM public.project_milestone
UNION ALL SELECT id,owner_user_id,'task' FROM public.task;
CREATE FUNCTION private.sync_progress_identity() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_owner uuid; v_type text:=TG_ARGV[0];
BEGIN
 IF TG_OP='DELETE' THEN
  DELETE FROM public.progress_node WHERE id=OLD.id AND entity_type=v_type;
  RETURN OLD;
 END IF;
 IF v_type='subgoal' THEN SELECT owner_user_id INTO v_owner FROM public.goal WHERE id=NEW.goal_id;
 ELSE v_owner:=NEW.owner_user_id; END IF;
 IF TG_OP='INSERT' THEN
  INSERT INTO public.progress_node(id,owner_user_id,entity_type) VALUES(NEW.id,v_owner,v_type);
 ELSE
  IF NEW.id IS DISTINCT FROM OLD.id OR NOT EXISTS(SELECT 1 FROM public.progress_node WHERE id=OLD.id AND owner_user_id=v_owner AND entity_type=v_type) THEN
   RAISE EXCEPTION 'Progress identity cannot change' USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.sync_progress_identity() FROM PUBLIC,anon,authenticated,service_role;
ALTER TABLE public.goal ADD CONSTRAINT goal_progress_identity_fk FOREIGN KEY(id) REFERENCES public.progress_node(id);
CREATE TRIGGER goal_progress_identity_before BEFORE INSERT OR UPDATE ON public.goal FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('goal');
CREATE TRIGGER goal_progress_identity_after_delete AFTER DELETE ON public.goal FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('goal');
ALTER TABLE public.subgoal ADD CONSTRAINT subgoal_progress_identity_fk FOREIGN KEY(id) REFERENCES public.progress_node(id);
CREATE TRIGGER subgoal_progress_identity_before BEFORE INSERT OR UPDATE ON public.subgoal FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('subgoal');
CREATE TRIGGER subgoal_progress_identity_after_delete AFTER DELETE ON public.subgoal FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('subgoal');
ALTER TABLE public.project ADD CONSTRAINT project_progress_identity_fk FOREIGN KEY(id) REFERENCES public.progress_node(id);
CREATE TRIGGER project_progress_identity_before BEFORE INSERT OR UPDATE ON public.project FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('project');
CREATE TRIGGER project_progress_identity_after_delete AFTER DELETE ON public.project FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('project');
ALTER TABLE public.project_milestone ADD CONSTRAINT project_milestone_progress_identity_fk FOREIGN KEY(id) REFERENCES public.progress_node(id);
CREATE TRIGGER project_milestone_progress_identity_before BEFORE INSERT OR UPDATE ON public.project_milestone FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('milestone');
CREATE TRIGGER project_milestone_progress_identity_after_delete AFTER DELETE ON public.project_milestone FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('milestone');
ALTER TABLE public.task ADD CONSTRAINT task_progress_identity_fk FOREIGN KEY(id) REFERENCES public.progress_node(id);
CREATE TRIGGER task_progress_identity_before BEFORE INSERT OR UPDATE ON public.task FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('task');
CREATE TRIGGER task_progress_identity_after_delete AFTER DELETE ON public.task FOR EACH ROW EXECUTE FUNCTION private.sync_progress_identity('task');
-- The row update serializes graph writers per owner; at higher isolation levels
-- PostgreSQL aborts conflicting snapshots rather than accepting an unseen edge.
CREATE FUNCTION private.validate_progress_dependency() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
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
CREATE TRIGGER progress_dependency_validate BEFORE INSERT OR UPDATE ON public.progress_dependency FOR EACH ROW EXECUTE FUNCTION private.validate_progress_dependency();
CREATE FUNCTION private.audit_progress_dependency() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN
  -- Physical purge removes the relation, not the other entity; retain minimal history until account purge.
  IF EXISTS(SELECT 1 FROM public.user_profile WHERE id=OLD.owner_user_id) THEN
   INSERT INTO public.progress_dependency_history(dependency_id,owner_user_id,revision,dependent_node_id,prerequisite_node_id,status) VALUES(OLD.id,OLD.owner_user_id,OLD.revision+1,OLD.dependent_node_id,OLD.prerequisite_node_id,'purged');
  END IF;
  RETURN OLD;
 END IF;
 INSERT INTO public.progress_dependency_history(dependency_id,owner_user_id,revision,dependent_node_id,prerequisite_node_id,status) VALUES(NEW.id,NEW.owner_user_id,NEW.revision,NEW.dependent_node_id,NEW.prerequisite_node_id,NEW.status);
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.audit_progress_dependency() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER progress_dependency_audit AFTER INSERT OR UPDATE OR DELETE ON public.progress_dependency FOR EACH ROW EXECUTE FUNCTION private.audit_progress_dependency();
-- No duplicate titles or statuses stored in ProgressNode. RLS applies on every source.
CREATE VIEW public.progress_node_detail WITH(security_invoker=true) AS
SELECT n.id,n.owner_user_id,n.entity_type,g.title,g.status,(g.deleted_at IS NOT NULL OR g.archived_at IS NOT NULL) unavailable,(g.status='completed') satisfied
FROM public.progress_node n JOIN public.goal g ON g.id=n.id AND n.entity_type='goal'
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,s.title,s.status,(s.deleted_at IS NOT NULL OR s.archived_at IS NOT NULL OR g.deleted_at IS NOT NULL OR g.archived_at IS NOT NULL),(s.status='completed') FROM public.progress_node n JOIN public.subgoal s ON s.id=n.id AND n.entity_type='subgoal' JOIN public.goal g ON g.id=s.goal_id
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,p.name,p.status,(p.deleted_at IS NOT NULL OR p.archived_at IS NOT NULL),(p.status='completed') FROM public.progress_node n JOIN public.project p ON p.id=n.id AND n.entity_type='project'
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,m.title,m.status,(p.deleted_at IS NOT NULL OR p.archived_at IS NOT NULL),(m.status='achieved') FROM public.progress_node n JOIN public.project_milestone m ON m.id=n.id AND n.entity_type='milestone' JOIN public.project p ON p.id=m.project_id
UNION ALL SELECT n.id,n.owner_user_id,n.entity_type,t.action,t.status,(t.deleted_at IS NOT NULL OR t.archived_at IS NOT NULL),(t.status='completed' AND t.completion_outcome='complete') FROM public.progress_node n JOIN public.task t ON t.id=n.id AND n.entity_type='task';
REVOKE ALL ON public.progress_node_detail FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_node_detail TO authenticated;
COMMIT;
