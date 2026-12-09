-- Personal project milestones and explicitly confirmed or dismissed capacity hypotheses.
ALTER TABLE public.project ADD CONSTRAINT project_id_owner_milestone_uq UNIQUE(id,owner_user_id);
CREATE TABLE public.project_milestone(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL,
 project_id uuid NOT NULL,
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 200),
 description text CHECK(description IS NULL OR char_length(description)<=2000),
 target_date date,
 status text NOT NULL DEFAULT 'todo' CHECK(status IN('todo','achieved','cancelled')),
 achieved_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(project_id,owner_user_id) REFERENCES public.project(id,owner_user_id) ON DELETE CASCADE,
 CHECK((status='achieved')=(achieved_at IS NOT NULL))
);
CREATE INDEX project_milestone_owner_project_idx ON public.project_milestone(owner_user_id,project_id);
ALTER TABLE public.project_milestone ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.project_milestone FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.project_milestone TO authenticated;
GRANT INSERT(id,owner_user_id,project_id,title,description,target_date),UPDATE(title,description,target_date,status) ON public.project_milestone TO authenticated;
CREATE POLICY milestone_read_self ON public.project_milestone FOR SELECT TO authenticated
 USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')
 AND EXISTS(SELECT 1 FROM public.project p WHERE p.id=project_milestone.project_id AND p.owner_user_id=project_milestone.owner_user_id AND p.deleted_at IS NULL));
CREATE POLICY milestone_create_self ON public.project_milestone FOR INSERT TO authenticated
 WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')
 AND EXISTS(SELECT 1 FROM public.project p WHERE p.id=project_milestone.project_id AND p.owner_user_id=project_milestone.owner_user_id AND p.deleted_at IS NULL AND p.archived_at IS NULL));
CREATE POLICY milestone_update_self ON public.project_milestone FOR UPDATE TO authenticated
 USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')
 AND EXISTS(SELECT 1 FROM public.project p WHERE p.id=project_milestone.project_id AND p.owner_user_id=project_milestone.owner_user_id AND p.deleted_at IS NULL AND p.archived_at IS NULL))
 WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')
 AND EXISTS(SELECT 1 FROM public.project p WHERE p.id=project_milestone.project_id AND p.owner_user_id=project_milestone.owner_user_id AND p.deleted_at IS NULL AND p.archived_at IS NULL));
CREATE FUNCTION private.touch_project_milestone() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 NEW.updated_at:=clock_timestamp();
 IF NEW.status='achieved' AND OLD.status<>'achieved' THEN NEW.achieved_at:=clock_timestamp();
 ELSIF NEW.status<>'achieved' THEN NEW.achieved_at:=NULL;
 ELSE NEW.achieved_at:=OLD.achieved_at; END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.touch_project_milestone() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER milestone_touch BEFORE UPDATE ON public.project_milestone FOR EACH ROW EXECUTE FUNCTION private.touch_project_milestone();
ALTER TABLE public.planner_day_setting ADD COLUMN preferred_capacity_minutes integer CHECK(preferred_capacity_minutes BETWEEN 0 AND 1440),
 ADD COLUMN dismissed_capacity_minutes integer CHECK(dismissed_capacity_minutes BETWEEN 0 AND 1440);
GRANT INSERT(preferred_capacity_minutes,dismissed_capacity_minutes),UPDATE(preferred_capacity_minutes,dismissed_capacity_minutes) ON public.planner_day_setting TO authenticated;
CREATE OR REPLACE FUNCTION public.search_personal_records(p_query text,p_limit integer DEFAULT 50)
 RETURNS TABLE(kind text,record_id uuid,title text,detail text,archived boolean,parent_id uuid)
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
 WITH owner AS (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'),
 records AS (
 SELECT 'area'::text AS kind,a.id AS record_id,a.title,coalesce(a.description,'') AS detail,a.archived_at IS NOT NULL AS archived,NULL::uuid AS parent_id FROM public.life_area a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'goal',a.id,a.title,concat_ws(' · ',a.reason,a.expected_result),a.archived_at IS NOT NULL,a.life_area_id FROM public.goal a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'subgoal',a.id,a.title,coalesce(a.expected_result,''),a.archived_at IS NOT NULL OR g.archived_at IS NOT NULL,a.goal_id FROM public.subgoal a JOIN public.goal g ON g.id=a.goal_id JOIN owner o ON o.id=g.owner_user_id WHERE a.deleted_at IS NULL AND g.deleted_at IS NULL
 UNION ALL SELECT 'project',a.id,a.name,coalesce(a.purpose,''),a.archived_at IS NOT NULL,NULL FROM public.project a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'milestone',m.id,m.title,concat_ws(' · ',p.name,m.description),p.archived_at IS NOT NULL,p.id FROM public.project_milestone m JOIN public.project p ON p.id=m.project_id AND p.owner_user_id=m.owner_user_id JOIN owner o ON o.id=m.owner_user_id WHERE p.deleted_at IS NULL
 UNION ALL SELECT 'task',a.id,a.action,coalesce(a.description,''),a.archived_at IS NOT NULL,NULL FROM public.task a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'note',a.id,coalesce(nullif(a.title,''),'Nota sin título'),coalesce(a.content,''),a.archived_at IS NOT NULL,NULL FROM public.note_idea a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'list',a.id,a.name,coalesce(a.purpose,''),a.archived_at IS NOT NULL,NULL FROM public.user_list a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'list_item',a.id,a.content,l.name,l.archived_at IS NOT NULL,l.id FROM public.list_item a JOIN public.user_list l ON l.id=a.list_id JOIN owner o ON o.id=l.owner_user_id WHERE l.deleted_at IS NULL
 )
 SELECT r.kind,r.record_id,r.title,left(r.detail,500),r.archived,r.parent_id FROM records r
 WHERE char_length(btrim(p_query)) BETWEEN 2 AND 100 AND strpos(lower(concat_ws(' ',r.title,r.detail)),lower(btrim(p_query)))>0
 ORDER BY r.archived,r.kind,r.title,r.record_id LIMIT greatest(1,least(coalesce(p_limit,50),50))
$f$;
REVOKE ALL ON FUNCTION public.search_personal_records(text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.search_personal_records(text,integer) TO authenticated;

CREATE OR REPLACE FUNCTION private.capture_planner_day_summary(p_owner uuid,p_now timestamptz,p_manual boolean)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_zone text; v_day date; v_start timestamptz; v_end timestamptz;
 v_complete integer; v_partial integer; v_block integer; v_cancel integer; v_pending integer; v_finished integer;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=p_owner AND account_status='active') THEN RETURN false; END IF;
 v_zone:=private.planner_owner_zone(p_owner);v_day:=(p_now AT TIME ZONE v_zone)::date;
 v_start:=v_day::timestamp AT TIME ZONE v_zone;v_end:=(v_day+1)::timestamp AT TIME ZONE v_zone;
 SELECT count(*) INTO v_complete FROM (
 SELECT id AS task_id FROM public.task WHERE owner_user_id=p_owner AND deleted_at IS NULL AND status='completed' AND completed_at>=v_start AND completed_at<v_end AND completed_at<=p_now
 UNION SELECT task_id FROM public.planner_execution_event WHERE owner_user_id=p_owner AND action='complete' AND occurred_at>=v_start AND occurred_at<v_end AND occurred_at<=p_now
 ) completed;
 SELECT count(*) FILTER(WHERE action='partial'),count(*) FILTER(WHERE action='block'),count(*) FILTER(WHERE action='cancel') INTO v_partial,v_block,v_cancel
 FROM public.planner_execution_event WHERE owner_user_id=p_owner AND occurred_at>=v_start AND occurred_at<v_end AND occurred_at<=p_now;
 SELECT count(*) INTO v_pending FROM public.task WHERE owner_user_id=p_owner AND deleted_at IS NULL AND archived_at IS NULL AND status NOT IN('completed','cancelled');
 SELECT count(*) INTO v_finished FROM (
 SELECT e.id FROM public.calendar_event e WHERE e.owner_user_id=p_owner AND e.deleted_at IS NULL AND e.recurrence_rule IS NULL AND e.event_status='finished'
 AND ((e.temporal_kind='all_day' AND e.start_date<=v_day AND e.end_date_exclusive>v_day) OR (e.temporal_kind<>'all_day' AND e.starts_at<v_end AND e.ends_at>v_start))
 UNION ALL SELECT o.id FROM public.calendar_event_occurrence o JOIN public.calendar_event e ON e.id=o.calendar_event_id AND e.owner_user_id=o.owner_user_id
 WHERE o.owner_user_id=p_owner AND e.deleted_at IS NULL AND o.occurrence_status='completed'
 AND ((o.temporal_kind='all_day' AND o.start_date<=v_day AND o.end_date_exclusive>v_day) OR (o.temporal_kind<>'all_day' AND o.starts_at<v_end AND o.ends_at>v_start))
 ) finished;
 INSERT INTO public.planner_day_summary AS old(owner_user_id,plan_date,prepared_at,time_zone,completed_tasks,partial_results,blocked_results,cancelled_results,pending_tasks,finished_events,manually_closed)
 VALUES(p_owner,v_day,p_now,v_zone,v_complete,v_partial,v_block,v_cancel,v_pending,v_finished,p_manual)
 ON CONFLICT(owner_user_id,plan_date) DO UPDATE SET prepared_at=excluded.prepared_at,time_zone=excluded.time_zone,
 completed_tasks=excluded.completed_tasks,partial_results=excluded.partial_results,blocked_results=excluded.blocked_results,
 cancelled_results=excluded.cancelled_results,pending_tasks=excluded.pending_tasks,finished_events=excluded.finished_events,
 manually_closed=old.manually_closed OR excluded.manually_closed
 WHERE old.prepared_at<=excluded.prepared_at AND
 (old.time_zone,old.completed_tasks,old.partial_results,old.blocked_results,old.cancelled_results,old.pending_tasks,old.finished_events,old.manually_closed)
 IS DISTINCT FROM (excluded.time_zone,excluded.completed_tasks,excluded.partial_results,excluded.blocked_results,excluded.cancelled_results,excluded.pending_tasks,excluded.finished_events,old.manually_closed OR excluded.manually_closed);
 RETURN true;
END
$f$;
REVOKE ALL ON FUNCTION private.capture_planner_day_summary(uuid,timestamptz,boolean) FROM PUBLIC,anon,authenticated,service_role;

