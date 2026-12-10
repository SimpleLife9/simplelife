-- SL-06: private review, explicit opt-in discipline and actual postponement history.
CREATE TABLE public.task_deferral_event(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,task_id uuid NOT NULL REFERENCES public.task(id) ON DELETE CASCADE,
 previous_due_date date,new_due_date date,previous_due_at timestamptz,new_due_at timestamptz,
 occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK((previous_due_at IS NOT NULL AND new_due_at>previous_due_at) OR (previous_due_at IS NULL AND new_due_at IS NULL AND previous_due_date IS NOT NULL AND new_due_date>previous_due_date))
);
CREATE INDEX task_deferral_owner_time_idx ON public.task_deferral_event(owner_user_id,occurred_at);
CREATE FUNCTION private.capture_task_deferral() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF (OLD.due_at IS NOT NULL AND NEW.due_at>OLD.due_at) OR (OLD.due_at IS NULL AND NEW.due_at IS NULL AND OLD.due_date IS NOT NULL AND NEW.due_date>OLD.due_date) THEN
 IF NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=NEW.owner_user_id AND auth_user_id=auth.uid() AND account_status='active') THEN RETURN NEW;END IF;
 INSERT INTO public.task_deferral_event(id,owner_user_id,task_id,previous_due_date,new_due_date,previous_due_at,new_due_at)
 VALUES(private.uuidv7(),NEW.owner_user_id,NEW.id,OLD.due_date,NEW.due_date,OLD.due_at,NEW.due_at);
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.capture_task_deferral() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER task_record_deferral AFTER UPDATE OF due_date,due_at ON public.task FOR EACH ROW EXECUTE FUNCTION private.capture_task_deferral();
CREATE TABLE public.weekly_life_review(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,week_start date NOT NULL CHECK(extract(isodow from week_start)=1),
 revision integer NOT NULL CHECK(revision>=1),
 previous_revision integer GENERATED ALWAYS AS(CASE WHEN revision>1 THEN revision-1 ELSE NULL END) STORED,
 achievements text NOT NULL CHECK(char_length(achievements)<=4000),
 obstacles text NOT NULL CHECK(char_length(obstacles)<=4000),
 next_priorities text NOT NULL CHECK(char_length(next_priorities)<=4000),
 recovery_plan text NOT NULL CHECK(char_length(recovery_plan)<=4000),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(owner_user_id,week_start,revision),
 FOREIGN KEY(owner_user_id,week_start,previous_revision) REFERENCES public.weekly_life_review(owner_user_id,week_start,revision)
);
CREATE TABLE public.life_pressure_preference(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,UNIQUE(owner_user_id),
 enabled boolean NOT NULL DEFAULT false,
 warning_count integer NOT NULL DEFAULT 2 CHECK(warning_count BETWEEN 1 AND 100),
 pressure_count integer NOT NULL DEFAULT 4 CHECK(pressure_count BETWEEN 2 AND 200),
 intervention_count integer NOT NULL DEFAULT 6 CHECK(intervention_count BETWEEN 3 AND 300),
 deferral_limit integer NOT NULL DEFAULT 3 CHECK(deferral_limit BETWEEN 1 AND 50),
 pause_until timestamptz,
 revision integer NOT NULL DEFAULT 1 CHECK(revision>=1),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(warning_count<pressure_count AND pressure_count<intervention_count)
);
CREATE FUNCTION private.validate_pressure_preference() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.pause_until>clock_timestamp()+interval '7 days 1 minute' THEN RAISE EXCEPTION 'Pause too long' USING ERRCODE='23514';END IF;
 IF TG_OP='UPDATE' THEN NEW.revision:=OLD.revision+1;NEW.updated_at:=clock_timestamp();END IF;RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_pressure_preference() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER pressure_preference_validate BEFORE INSERT OR UPDATE ON public.life_pressure_preference FOR EACH ROW EXECUTE FUNCTION private.validate_pressure_preference();
CREATE TABLE public.life_pressure_checkin(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 observed_level text NOT NULL CHECK(observed_level IN('normal','warning','pressure','intervention')),
 cause text NOT NULL CHECK(cause IN('time','resources','clarity','priority','rest','unexpected','other','unknown')),
 explanation text NOT NULL CHECK(char_length(explanation)<=2000),
 recovery_plan text NOT NULL CHECK(char_length(recovery_plan)<=4000),
 decision text NOT NULL CHECK(decision IN('confirm','correct','dismiss')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE public.task_deferral_event ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.task_deferral_event FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.task_deferral_event TO authenticated;
CREATE POLICY task_deferral_event_read ON public.task_deferral_event FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.weekly_life_review ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.weekly_life_review FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.weekly_life_review TO authenticated;
CREATE POLICY weekly_life_review_read ON public.weekly_life_review FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.life_pressure_preference ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.life_pressure_preference FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.life_pressure_preference TO authenticated;
CREATE POLICY life_pressure_preference_read ON public.life_pressure_preference FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.life_pressure_checkin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.life_pressure_checkin FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.life_pressure_checkin TO authenticated;
CREATE POLICY life_pressure_checkin_read ON public.life_pressure_checkin FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY weekly_life_review_insert ON public.weekly_life_review FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER weekly_life_review_audit AFTER INSERT ON public.weekly_life_review FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE POLICY life_pressure_preference_insert ON public.life_pressure_preference FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER life_pressure_preference_audit AFTER INSERT OR UPDATE ON public.life_pressure_preference FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
CREATE POLICY life_pressure_checkin_insert ON public.life_pressure_checkin FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER life_pressure_checkin_audit AFTER INSERT ON public.life_pressure_checkin FOR EACH ROW EXECUTE FUNCTION private.audit_sl06_record();
GRANT INSERT(id,owner_user_id,week_start,revision,achievements,obstacles,next_priorities,recovery_plan) ON public.weekly_life_review TO authenticated;
GRANT INSERT(id,owner_user_id,enabled,warning_count,pressure_count,intervention_count,deferral_limit,pause_until),UPDATE(enabled,warning_count,pressure_count,intervention_count,deferral_limit,pause_until) ON public.life_pressure_preference TO authenticated;
CREATE POLICY pressure_preference_update ON public.life_pressure_preference FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,observed_level,cause,explanation,recovery_plan,decision) ON public.life_pressure_checkin TO authenticated;
-- Use existing confirmed contributions. Multiple current areas are ambiguous, never allocated twice.
CREATE VIEW public.task_area_attribution WITH(security_invoker=true) AS
WITH links AS(
 SELECT t.id,t.owner_user_id,r.goal_id,r.subgoal_id FROM public.task t JOIN public.contribution_relation r ON r.task_id=t.id AND r.relation_status='confirmed'
 UNION
 SELECT t.id,t.owner_user_id,r.goal_id,r.subgoal_id FROM public.task t JOIN public.task_project_link l ON l.task_id=t.id JOIN public.contribution_relation r ON r.project_id=l.project_id AND r.relation_status='confirmed'
), areas AS(
 SELECT DISTINCT l.id,l.owner_user_id,g.life_area_id
 FROM links l LEFT JOIN public.subgoal s ON s.id=l.subgoal_id JOIN public.goal g ON g.id=coalesce(l.goal_id,s.goal_id) AND g.owner_user_id=l.owner_user_id JOIN public.life_area ar ON ar.id=g.life_area_id AND ar.owner_user_id=l.owner_user_id
 WHERE g.archived_at IS NULL AND g.deleted_at IS NULL AND ar.archived_at IS NULL AND ar.deleted_at IS NULL AND (l.subgoal_id IS NULL OR (s.id IS NOT NULL AND s.archived_at IS NULL AND s.deleted_at IS NULL))
)
SELECT t.id,t.owner_user_id,CASE WHEN count(DISTINCT a.life_area_id)=1 THEN (array_agg(DISTINCT a.life_area_id) FILTER(WHERE a.life_area_id IS NOT NULL))[1] ELSE NULL END area_id,count(DISTINCT a.life_area_id) area_count
FROM public.task t LEFT JOIN areas a ON a.id=t.id AND a.owner_user_id=t.owner_user_id GROUP BY t.id,t.owner_user_id;
REVOKE ALL ON public.task_area_attribution FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.task_area_attribution TO authenticated;
