-- SL-05: explicit manual criteria, alternative paths, and one authoritative gate.
ALTER TABLE public.progress_dependency ADD COLUMN alternative_group text CHECK(alternative_group IS NULL OR (alternative_group=btrim(alternative_group) AND char_length(alternative_group) BETWEEN 1 AND 100));
GRANT INSERT(alternative_group),UPDATE(alternative_group) ON public.progress_dependency TO authenticated;
ALTER TABLE public.progress_dependency_history ADD COLUMN alternative_group text;
ALTER TABLE public.progress_dependency_history ADD COLUMN rationale text;
CREATE OR REPLACE FUNCTION private.audit_progress_dependency() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN
 IF EXISTS(SELECT 1 FROM public.user_profile WHERE id=OLD.owner_user_id) THEN
 INSERT INTO public.progress_dependency_history(dependency_id,owner_user_id,revision,dependent_node_id,prerequisite_node_id,status,alternative_group,rationale) VALUES(OLD.id,OLD.owner_user_id,OLD.revision+1,OLD.dependent_node_id,OLD.prerequisite_node_id,'purged',OLD.alternative_group,NULL);
 END IF;RETURN OLD;END IF;
 INSERT INTO public.progress_dependency_history(dependency_id,owner_user_id,revision,dependent_node_id,prerequisite_node_id,status,alternative_group,rationale) VALUES(NEW.id,NEW.owner_user_id,NEW.revision,NEW.dependent_node_id,NEW.prerequisite_node_id,NEW.status,NEW.alternative_group,NEW.rationale);
 RETURN NEW;
END $f$;
CREATE TABLE public.progress_condition(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 dependent_node_id uuid NOT NULL,
 kind text NOT NULL CHECK(kind IN('money','resource','time','metric','external','stability')),
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 200),
 rationale text NOT NULL CHECK(char_length(btrim(rationale)) BETWEEN 1 AND 2000),
 alternative_group text CHECK(alternative_group IS NULL OR (alternative_group=btrim(alternative_group) AND char_length(alternative_group) BETWEEN 1 AND 100)),
 status text NOT NULL DEFAULT 'suggested' CHECK(status IN('suggested','confirmed','rejected','withdrawn')),
 comparison text NOT NULL CHECK(comparison IN('manual','gte','lte')),
 target_value numeric CHECK(target_value BETWEEN -1000000000000 AND 1000000000000),
 unit text CHECK(char_length(btrim(unit)) BETWEEN 1 AND 40),
 observed_value numeric CHECK(observed_value BETWEEN -1000000000000 AND 1000000000000),
 observed_state text CHECK(observed_state IN('satisfied','pending')),
 evidence_note text CHECK(char_length(btrim(evidence_note)) BETWEEN 1 AND 2000),
 observed_on date,
 valid_until date,
 revision integer NOT NULL DEFAULT 1 CHECK(revision>=1),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(dependent_node_id,owner_user_id) REFERENCES public.progress_node(id,owner_user_id) ON DELETE CASCADE,
 CHECK((comparison='manual' AND target_value IS NULL AND unit IS NULL AND observed_value IS NULL) OR (comparison IN('gte','lte') AND target_value IS NOT NULL AND unit IS NOT NULL AND observed_state IS NULL)),
 CHECK((observed_state IS NULL AND observed_value IS NULL AND evidence_note IS NULL AND observed_on IS NULL) OR ((observed_state IS NOT NULL OR observed_value IS NOT NULL) AND evidence_note IS NOT NULL AND observed_on IS NOT NULL)),
 CHECK(valid_until IS NULL OR (observed_on IS NOT NULL AND valid_until>=observed_on))
);
CREATE INDEX progress_condition_owner_node_idx ON public.progress_condition(owner_user_id,dependent_node_id);
CREATE TABLE public.progress_condition_history(
 condition_id uuid NOT NULL,owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 revision integer NOT NULL,snapshot jsonb NOT NULL,changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),PRIMARY KEY(condition_id,revision)
);
CREATE INDEX progress_condition_history_owner_idx ON public.progress_condition_history(owner_user_id);
ALTER TABLE public.progress_condition ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.progress_condition FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_condition TO authenticated;
CREATE POLICY progress_condition_read ON public.progress_condition FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.progress_condition_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.progress_condition_history FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_condition_history TO authenticated;
CREATE POLICY progress_condition_history_read ON public.progress_condition_history FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,dependent_node_id,kind,title,rationale,alternative_group,status,comparison,target_value,unit,observed_value,observed_state,evidence_note,observed_on,valid_until),UPDATE(title,rationale,alternative_group,status,observed_value,observed_state,evidence_note,observed_on,valid_until) ON public.progress_condition TO authenticated;
CREATE POLICY progress_condition_create ON public.progress_condition FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY progress_condition_update ON public.progress_condition FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE FUNCTION private.validate_progress_condition() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF current_setting('role',true)='authenticated' AND NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=NEW.owner_user_id AND auth_user_id=auth.uid() AND account_status='active') THEN RAISE EXCEPTION 'Progress owner unavailable' USING ERRCODE='42501';END IF;
 IF NOT EXISTS(SELECT 1 FROM public.progress_node WHERE id=NEW.dependent_node_id AND owner_user_id=NEW.owner_user_id) THEN RAISE EXCEPTION 'Progress endpoint unavailable' USING ERRCODE='42501';END IF;
 IF NEW.observed_on>CURRENT_DATE THEN RAISE EXCEPTION 'Observation cannot be future' USING ERRCODE='23514';END IF;
 IF TG_OP='UPDATE' THEN
 IF (NEW.id,NEW.owner_user_id,NEW.dependent_node_id,NEW.kind,NEW.comparison,NEW.target_value,NEW.unit) IS DISTINCT FROM (OLD.id,OLD.owner_user_id,OLD.dependent_node_id,OLD.kind,OLD.comparison,OLD.target_value,OLD.unit) THEN RAISE EXCEPTION 'Criterion identity immutable' USING ERRCODE='22023';END IF;
 NEW.revision:=OLD.revision+1;NEW.updated_at:=clock_timestamp();
 END IF;
 INSERT INTO private.progress_graph_guard(owner_user_id) VALUES(NEW.owner_user_id) ON CONFLICT(owner_user_id) DO UPDATE SET version=private.progress_graph_guard.version+1;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_progress_condition() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER progress_condition_validate BEFORE INSERT OR UPDATE ON public.progress_condition FOR EACH ROW EXECUTE FUNCTION private.validate_progress_condition();
CREATE FUNCTION private.audit_progress_condition() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN
 IF EXISTS(SELECT 1 FROM public.user_profile WHERE id=OLD.owner_user_id) THEN INSERT INTO public.progress_condition_history(condition_id,owner_user_id,revision,snapshot) VALUES(OLD.id,OLD.owner_user_id,OLD.revision+1,jsonb_build_object('status','purged','dependent_node_id',OLD.dependent_node_id));END IF;RETURN OLD;END IF;
 INSERT INTO public.progress_condition_history(condition_id,owner_user_id,revision,snapshot) VALUES(NEW.id,NEW.owner_user_id,NEW.revision,to_jsonb(NEW));RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.audit_progress_condition() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER progress_condition_audit AFTER INSERT OR UPDATE OR DELETE ON public.progress_condition FOR EACH ROW EXECUTE FUNCTION private.audit_progress_condition();
CREATE VIEW public.progress_requirement_state WITH(security_invoker=true) AS
SELECT d.id,d.owner_user_id,d.dependent_node_id,d.prerequisite_node_id,d.alternative_group,d.status,d.rationale,
 CASE WHEN d.status='suggested' THEN 'suggested' WHEN p.id IS NULL OR p.unavailable OR p.status='cancelled' OR p.satisfied IS NULL THEN 'review' WHEN p.satisfied THEN 'satisfied' ELSE 'pending' END condition_state
FROM public.progress_dependency d LEFT JOIN public.progress_node_detail p ON p.id=d.prerequisite_node_id AND p.owner_user_id=d.owner_user_id WHERE d.status IN('suggested','confirmed')
UNION ALL
SELECT c.id,c.owner_user_id,c.dependent_node_id,NULL::uuid,c.alternative_group,c.status,c.rationale,
 CASE WHEN c.status='suggested' THEN 'suggested' WHEN c.observed_on IS NULL OR (c.valid_until IS NOT NULL AND c.valid_until<CURRENT_DATE) THEN 'review' WHEN c.comparison='manual' THEN c.observed_state WHEN (c.comparison='gte' AND c.observed_value>=c.target_value) OR (c.comparison='lte' AND c.observed_value<=c.target_value) THEN 'satisfied' ELSE 'pending' END
FROM public.progress_condition c WHERE c.status IN('suggested','confirmed');
REVOKE ALL ON public.progress_requirement_state FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.progress_requirement_state TO authenticated;
-- Each unnamed requirement is mandatory; each explicitly named group needs one satisfied confirmed member.
CREATE VIEW public.progress_requirement_group_state WITH(security_invoker=true) AS
SELECT owner_user_id,dependent_node_id,CASE WHEN alternative_group IS NULL THEN 'id:'||id::text ELSE 'group:'||alternative_group END group_key,
 CASE WHEN bool_or(condition_state='satisfied') THEN 'satisfied' WHEN bool_or(condition_state='review') THEN 'review' ELSE 'pending' END group_state
FROM public.progress_requirement_state WHERE status='confirmed'
GROUP BY owner_user_id,dependent_node_id,CASE WHEN alternative_group IS NULL THEN 'id:'||id::text ELSE 'group:'||alternative_group END;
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
