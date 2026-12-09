-- SL-03: private automatic daily summary and RLS-scoped personal search.
CREATE TABLE public.planner_day_setting(
 owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
 close_time time without time zone,
 auto_replan boolean NOT NULL DEFAULT false,
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.planner_day_summary(
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 plan_date date NOT NULL,
 prepared_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 time_zone text NOT NULL,
 completed_tasks integer NOT NULL CHECK(completed_tasks>=0),
 partial_results integer NOT NULL CHECK(partial_results>=0),
 blocked_results integer NOT NULL CHECK(blocked_results>=0),
 cancelled_results integer NOT NULL CHECK(cancelled_results>=0),
 pending_tasks integer NOT NULL CHECK(pending_tasks>=0),
 finished_events integer NOT NULL CHECK(finished_events>=0),
 manually_closed boolean NOT NULL DEFAULT false,
 PRIMARY KEY(owner_user_id,plan_date)
);
ALTER TABLE public.planner_day_setting ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.planner_day_summary ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.planner_day_setting,public.planner_day_summary FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.planner_day_setting,public.planner_day_summary TO authenticated;
GRANT INSERT(owner_user_id,close_time,auto_replan),UPDATE(close_time,auto_replan) ON public.planner_day_setting TO authenticated;
CREATE POLICY planner_setting_self ON public.planner_day_setting FOR ALL TO authenticated
 USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'))
 WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY planner_summary_self ON public.planner_day_summary FOR SELECT TO authenticated
 USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER planner_setting_touch BEFORE UPDATE ON public.planner_day_setting FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
CREATE FUNCTION private.planner_owner_zone(p_owner uuid) RETURNS text LANGUAGE sql STABLE SET search_path=pg_catalog AS $f$
 SELECT coalesce((SELECT u.time_zone FROM public.user_preference u JOIN pg_catalog.pg_timezone_names z ON z.name=u.time_zone WHERE u.user_id=p_owner),'America/Havana')
$f$;
REVOKE ALL ON FUNCTION private.planner_owner_zone(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.capture_planner_day_summary(p_owner uuid,p_now timestamptz,p_manual boolean)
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
 SELECT count(*) INTO v_finished FROM public.calendar_event WHERE owner_user_id=p_owner AND deleted_at IS NULL AND recurrence_rule IS NULL AND event_status='finished'
 AND ((temporal_kind='all_day' AND start_date<=v_day AND end_date_exclusive>v_day) OR (temporal_kind<>'all_day' AND starts_at<v_end AND ends_at>v_start));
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
CREATE FUNCTION private.planner_summary_on_close() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.decision='closed' AND NEW.plan_date=(clock_timestamp() AT TIME ZONE private.planner_owner_zone(NEW.owner_user_id))::date THEN
  PERFORM private.capture_planner_day_summary(NEW.owner_user_id,clock_timestamp(),true);
 END IF;
 RETURN NEW;
END
$f$;
REVOKE ALL ON FUNCTION private.planner_summary_on_close() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER planner_summary_on_close AFTER INSERT ON public.daily_plan_decision FOR EACH ROW EXECUTE FUNCTION private.planner_summary_on_close();
CREATE FUNCTION private.refresh_planner_day_summaries(p_now timestamptz DEFAULT clock_timestamp()) RETURNS integer
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r record; v_count integer:=0;
BEGIN
 FOR r IN SELECT p.id FROM public.user_profile p LEFT JOIN public.planner_day_setting s ON s.owner_user_id=p.id
 CROSS JOIN LATERAL (SELECT p_now AT TIME ZONE private.planner_owner_zone(p.id) AS local_now) z
 WHERE p.account_status='active' AND ((s.close_time IS NOT NULL AND z.local_now::time>=s.close_time)
 OR EXISTS(SELECT 1 FROM public.planner_day_summary d WHERE d.owner_user_id=p.id AND d.plan_date=z.local_now::date))
 LOOP PERFORM private.capture_planner_day_summary(r.id,p_now,false);v_count:=v_count+1; END LOOP;
 RETURN v_count;
END
$f$;
REVOKE ALL ON FUNCTION private.refresh_planner_day_summaries(timestamptz) FROM PUBLIC,anon,authenticated,service_role;
DO $cron$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_extension WHERE extname='pg_cron') THEN
  PERFORM cron.schedule('simplelife-planner-day-summary','*/5 * * * *','SELECT private.refresh_planner_day_summaries()');
 END IF;
END $cron$;
CREATE FUNCTION public.search_personal_records(p_query text,p_limit integer DEFAULT 50)
 RETURNS TABLE(kind text,record_id uuid,title text,detail text,archived boolean,parent_id uuid)
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
 WITH owner AS (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'),
 records AS (
 SELECT 'area'::text AS kind,a.id AS record_id,a.title,coalesce(a.description,'') AS detail,a.archived_at IS NOT NULL AS archived,NULL::uuid AS parent_id FROM public.life_area a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'goal',a.id,a.title,concat_ws(' · ',a.reason,a.expected_result),a.archived_at IS NOT NULL,a.life_area_id FROM public.goal a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'subgoal',a.id,a.title,coalesce(a.expected_result,''),a.archived_at IS NOT NULL OR g.archived_at IS NOT NULL,a.goal_id FROM public.subgoal a JOIN public.goal g ON g.id=a.goal_id JOIN owner o ON o.id=g.owner_user_id WHERE a.deleted_at IS NULL AND g.deleted_at IS NULL
 UNION ALL SELECT 'project',a.id,a.name,coalesce(a.purpose,''),a.archived_at IS NOT NULL,NULL FROM public.project a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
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
