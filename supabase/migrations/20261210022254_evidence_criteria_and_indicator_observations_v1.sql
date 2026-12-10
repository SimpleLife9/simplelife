-- SL-06 evidence and indicator foundations; original records are never copied into links.
CREATE TABLE public.success_criterion(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 200),
 goal_id uuid REFERENCES public.goal(id) ON DELETE RESTRICT,
subgoal_id uuid REFERENCES public.subgoal(id) ON DELETE RESTRICT,
project_id uuid REFERENCES public.project(id) ON DELETE RESTRICT,
project_milestone_id uuid REFERENCES public.project_milestone(id) ON DELETE RESTRICT,
 target_node_id uuid GENERATED ALWAYS AS (coalesce(goal_id,subgoal_id,project_id,project_milestone_id)) STORED,
 description text NOT NULL CHECK(char_length(btrim(description)) BETWEEN 1 AND 2000),
 comparison text NOT NULL CHECK(comparison IN('manual','gte','lte')),
 target_value numeric CHECK(target_value BETWEEN -1000000000000 AND 1000000000000),
 unit text CHECK(char_length(btrim(unit)) BETWEEN 1 AND 40),
 valid_until date,
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','retired')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id),
 CHECK(num_nonnulls(goal_id,subgoal_id,project_id,project_milestone_id)=1),
 CHECK((comparison='manual' AND target_value IS NULL AND unit IS NULL) OR (comparison IN('gte','lte') AND target_value IS NOT NULL AND unit IS NOT NULL)),
 FOREIGN KEY(target_node_id,owner_user_id) REFERENCES public.progress_node(id,owner_user_id) ON DELETE RESTRICT
);
CREATE TABLE public.evidence(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 200),
 kind text NOT NULL CHECK(kind IN('manual','document_reference','observation','result')),
 source text NOT NULL CHECK(char_length(btrim(source)) BETWEEN 1 AND 1000),
 description text NOT NULL CHECK(char_length(btrim(description)) BETWEEN 1 AND 4000),
 occurred_on date NOT NULL,
 provenance text NOT NULL CHECK(provenance IN('recorded','estimated','verified')),
 numeric_value numeric CHECK(numeric_value BETWEEN -1000000000000 AND 1000000000000),
 unit text CHECK(char_length(btrim(unit)) BETWEEN 1 AND 40),
 valid_until date,
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','withdrawn')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id),
 CHECK((numeric_value IS NULL)=(unit IS NULL)),CHECK(valid_until IS NULL OR valid_until>=occurred_on)
);
CREATE TABLE public.evidence_relation(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 evidence_id uuid NOT NULL,
 success_criterion_id uuid,
 goal_id uuid REFERENCES public.goal(id) ON DELETE RESTRICT,
subgoal_id uuid REFERENCES public.subgoal(id) ON DELETE RESTRICT,
project_id uuid REFERENCES public.project(id) ON DELETE RESTRICT,
project_milestone_id uuid REFERENCES public.project_milestone(id) ON DELETE RESTRICT,
 target_node_id uuid GENERATED ALWAYS AS(coalesce(goal_id,subgoal_id,project_id,project_milestone_id)) STORED,
 status text NOT NULL DEFAULT 'suggested' CHECK(status IN('suggested','confirmed','rejected','withdrawn')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(num_nonnulls(success_criterion_id,goal_id,subgoal_id,project_id,project_milestone_id)=1),
 FOREIGN KEY(evidence_id,owner_user_id) REFERENCES public.evidence(id,owner_user_id) ON DELETE RESTRICT,
 FOREIGN KEY(success_criterion_id,owner_user_id) REFERENCES public.success_criterion(id,owner_user_id) ON DELETE RESTRICT,
 FOREIGN KEY(target_node_id,owner_user_id) REFERENCES public.progress_node(id,owner_user_id) ON DELETE RESTRICT,
 UNIQUE NULLS NOT DISTINCT(owner_user_id,evidence_id,success_criterion_id,goal_id,subgoal_id,project_id,project_milestone_id)
);
CREATE TABLE public.indicator_definition(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 200),
 life_area_id uuid,
 unit text NOT NULL CHECK(char_length(btrim(unit)) BETWEEN 1 AND 40),
 method text NOT NULL CHECK(char_length(btrim(method)) BETWEEN 1 AND 2000),
 periodicity text NOT NULL CHECK(periodicity IN('daily','weekly','monthly','annual','irregular')),
 target_value numeric CHECK(target_value BETWEEN -1000000000000 AND 1000000000000),
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','retired')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id,unit),
 FOREIGN KEY(life_area_id,owner_user_id) REFERENCES public.life_area(id,owner_user_id) ON DELETE RESTRICT
);
CREATE TABLE public.indicator_observation(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,indicator_definition_id uuid NOT NULL,
 value numeric NOT NULL CHECK(value BETWEEN -1000000000000 AND 1000000000000),
 unit text NOT NULL,
 period_start date NOT NULL,period_end date NOT NULL CHECK(period_end>=period_start),
 observed_on date NOT NULL,
 source text NOT NULL CHECK(char_length(btrim(source)) BETWEEN 1 AND 1000),
 provenance text NOT NULL CHECK(provenance IN('recorded','estimated','verified')),
 revision integer NOT NULL DEFAULT 1 CHECK(revision>=1),
 previous_revision integer GENERATED ALWAYS AS(CASE WHEN revision>1 THEN revision-1 ELSE NULL END) STORED,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(indicator_definition_id,owner_user_id,unit) REFERENCES public.indicator_definition(id,owner_user_id,unit) ON DELETE RESTRICT,
 UNIQUE(owner_user_id,indicator_definition_id,period_start,period_end,revision),
 FOREIGN KEY(owner_user_id,indicator_definition_id,period_start,period_end,previous_revision) REFERENCES public.indicator_observation(owner_user_id,indicator_definition_id,period_start,period_end,revision)
);
ALTER TABLE public.success_criterion ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.success_criterion FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.success_criterion TO authenticated;
CREATE POLICY success_criterion_read ON public.success_criterion FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY success_criterion_insert ON public.success_criterion FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.evidence ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.evidence FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.evidence TO authenticated;
CREATE POLICY evidence_read ON public.evidence FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY evidence_insert ON public.evidence FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.evidence_relation ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.evidence_relation FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.evidence_relation TO authenticated;
CREATE POLICY evidence_relation_read ON public.evidence_relation FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY evidence_relation_insert ON public.evidence_relation FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.indicator_definition ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.indicator_definition FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.indicator_definition TO authenticated;
CREATE POLICY indicator_definition_read ON public.indicator_definition FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY indicator_definition_insert ON public.indicator_definition FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.indicator_observation ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.indicator_observation FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.indicator_observation TO authenticated;
CREATE POLICY indicator_observation_read ON public.indicator_observation FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY indicator_observation_insert ON public.indicator_observation FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,title,goal_id,subgoal_id,project_id,project_milestone_id,description,comparison,target_value,unit,valid_until,status),UPDATE(status) ON public.success_criterion TO authenticated;
GRANT INSERT(id,owner_user_id,title,kind,source,description,occurred_on,provenance,numeric_value,unit,valid_until,status),UPDATE(status) ON public.evidence TO authenticated;
GRANT INSERT(id,owner_user_id,evidence_id,success_criterion_id,goal_id,subgoal_id,project_id,project_milestone_id,status),UPDATE(status) ON public.evidence_relation TO authenticated;
GRANT INSERT(id,owner_user_id,title,life_area_id,unit,method,periodicity,target_value,status),UPDATE(status) ON public.indicator_definition TO authenticated;
GRANT INSERT(id,owner_user_id,indicator_definition_id,value,unit,period_start,period_end,observed_on,source,provenance,revision) ON public.indicator_observation TO authenticated;
CREATE POLICY success_criterion_update ON public.success_criterion FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER success_criterion_touch BEFORE UPDATE ON public.success_criterion FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE POLICY evidence_update ON public.evidence FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER evidence_touch BEFORE UPDATE ON public.evidence FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE POLICY evidence_relation_update ON public.evidence_relation FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER evidence_relation_touch BEFORE UPDATE ON public.evidence_relation FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE POLICY indicator_definition_update ON public.indicator_definition FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER indicator_definition_touch BEFORE UPDATE ON public.indicator_definition FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE FUNCTION private.audit_sl06_record() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=NEW.owner_user_id AND auth_user_id=auth.uid() AND account_status='active') THEN RAISE EXCEPTION 'Owner unavailable' USING ERRCODE='42501';END IF;
 INSERT INTO public.audit_event(id,account_user_id,actor_user_id,action,entity_type,entity_id,result,source,details,occurred_at,recorded_at)
 VALUES(private.uuidv7(),NEW.owner_user_id,NEW.owner_user_id,TG_TABLE_NAME||CASE WHEN TG_OP='INSERT' THEN '.created' ELSE '.updated' END,TG_TABLE_NAME,NEW.id,'success','user',jsonb_build_object('operation',TG_OP,'status',to_jsonb(NEW)->>'status','revision',to_jsonb(NEW)->>'revision'),clock_timestamp(),clock_timestamp());
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.audit_sl06_record() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER success_criterion_audit AFTER INSERT OR UPDATE ON public.success_criterion FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE TRIGGER evidence_audit AFTER INSERT OR UPDATE ON public.evidence FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE TRIGGER evidence_relation_audit AFTER INSERT OR UPDATE ON public.evidence_relation FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE TRIGGER indicator_definition_audit AFTER INSERT OR UPDATE ON public.indicator_definition FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE TRIGGER indicator_observation_audit AFTER INSERT ON public.indicator_observation FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE FUNCTION private.validate_sl06_date() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_TABLE_NAME='evidence' THEN
 IF NEW.occurred_on>CURRENT_DATE THEN RAISE EXCEPTION 'Future evidence' USING ERRCODE='23514';END IF;
 ELSE
 IF NEW.observed_on>CURRENT_DATE OR NEW.period_end>NEW.observed_on THEN RAISE EXCEPTION 'Future observation or incomplete period' USING ERRCODE='23514';END IF;
 END IF;RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_sl06_date() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER evidence_date BEFORE INSERT ON public.evidence FOR EACH ROW EXECUTE FUNCTION private.validate_sl06_date();
CREATE TRIGGER indicator_observation_date BEFORE INSERT ON public.indicator_observation FOR EACH ROW EXECUTE FUNCTION private.validate_sl06_date();
-- Verification requires explicitly confirmed links, current verified evidence and compatible units.
-- Numeric criteria use any single qualifying observation, not sums of different facts.
CREATE VIEW public.success_criterion_state WITH(security_invoker=true) AS
SELECT c.id,c.owner_user_id,c.target_node_id,c.title,c.status,
 count(DISTINCT e.id) FILTER(WHERE r.status='confirmed' AND e.status='active' AND e.provenance='verified' AND (e.valid_until IS NULL OR e.valid_until>=CURRENT_DATE)) verified_count,
 CASE WHEN c.status='retired' THEN 'retired' WHEN c.valid_until<CURRENT_DATE THEN 'review'
 WHEN bool_or(r.status='confirmed' AND e.status='active' AND e.provenance='verified' AND (e.valid_until IS NULL OR e.valid_until>=CURRENT_DATE) AND (c.comparison='manual' OR (e.unit=c.unit AND ((c.comparison='gte' AND e.numeric_value>=c.target_value) OR (c.comparison='lte' AND e.numeric_value<=c.target_value))))) THEN 'satisfied' ELSE 'unproven' END criterion_state
FROM public.success_criterion c LEFT JOIN public.evidence_relation r ON r.success_criterion_id=c.id AND r.owner_user_id=c.owner_user_id LEFT JOIN public.evidence e ON e.id=r.evidence_id AND e.owner_user_id=c.owner_user_id
GROUP BY c.id,c.owner_user_id,c.target_node_id,c.title,c.status,c.valid_until,c.comparison,c.target_value,c.unit;
REVOKE ALL ON public.success_criterion_state FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.success_criterion_state TO authenticated;
