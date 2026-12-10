-- SL-04: owner-scoped links and all-or-nothing routine reuse.
CREATE TABLE public.habit_goal_link(
 habit_id uuid NOT NULL, goal_id uuid NOT NULL,
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 linked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(habit_id,goal_id),
 FOREIGN KEY(habit_id,owner_user_id) REFERENCES public.habit(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(goal_id) REFERENCES public.goal(id) ON DELETE CASCADE
);
ALTER TABLE public.habit_goal_link ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.habit_goal_link FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,DELETE ON public.habit_goal_link TO authenticated;
GRANT INSERT(habit_id,goal_id,owner_user_id) ON public.habit_goal_link TO authenticated;
CREATE POLICY habit_goal_read ON public.habit_goal_link FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_goal_add ON public.habit_goal_link FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active') AND EXISTS(SELECT 1 FROM public.goal g WHERE g.id=habit_goal_link.goal_id AND g.owner_user_id=habit_goal_link.owner_user_id AND g.deleted_at IS NULL AND g.archived_at IS NULL));
CREATE POLICY habit_goal_remove ON public.habit_goal_link FOR DELETE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE INDEX habit_goal_owner_idx ON public.habit_goal_link(owner_user_id,goal_id);

-- The client supplies UUIDv7 IDs; retries with the same session ID never duplicate exercises.
CREATE FUNCTION public.start_workout_from_routine(p_id uuid,p_owner uuid,p_routine uuid,p_habit uuid,p_title text,p_date date,p_zone text,p_item_ids uuid[])
 RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE existing public.workout_session%ROWTYPE; item record; n integer:=0; expected integer;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=p_owner AND auth_user_id=auth.uid() AND account_status='active') THEN RAISE EXCEPTION 'Owner unavailable' USING ERRCODE='42501';END IF;
 SELECT * INTO existing FROM public.workout_session WHERE id=p_id AND owner_user_id=p_owner;
 IF FOUND THEN
 IF existing.routine_id IS NOT DISTINCT FROM p_routine AND existing.habit_id IS NOT DISTINCT FROM p_habit AND existing.title=p_title AND existing.session_date=p_date AND existing.time_zone=p_zone THEN RETURN p_id; END IF;
 RAISE EXCEPTION 'Session key already used' USING ERRCODE='22023';
 END IF;
 IF p_routine IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.workout_routine WHERE id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL) THEN RAISE EXCEPTION 'Routine unavailable' USING ERRCODE='42501';END IF;
 IF p_habit IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.habit WHERE id=p_habit AND owner_user_id=p_owner AND status='active') THEN RAISE EXCEPTION 'Habit unavailable' USING ERRCODE='42501';END IF;
 SELECT count(*) INTO expected FROM public.workout_routine_item WHERE routine_id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL;
 IF expected<>coalesce(cardinality(p_item_ids),0) THEN RAISE EXCEPTION 'Routine changed; reload' USING ERRCODE='40001';END IF;
 INSERT INTO public.workout_session(id,owner_user_id,routine_id,habit_id,title,session_date,time_zone) VALUES(p_id,p_owner,p_routine,p_habit,p_title,p_date,p_zone);
 FOR item IN SELECT exercise_id FROM public.workout_routine_item WHERE routine_id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL ORDER BY position LOOP
 n:=n+1;
 INSERT INTO public.workout_session_exercise(id,owner_user_id,session_id,exercise_id,position) VALUES(p_item_ids[n],p_owner,p_id,item.exercise_id,n);
 END LOOP;
 IF n<>expected THEN RAISE EXCEPTION 'Routine changed; reload' USING ERRCODE='40001';END IF;
 RETURN p_id;
END $f$;
REVOKE ALL ON FUNCTION public.start_workout_from_routine(uuid,uuid,uuid,uuid,text,date,text,uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.start_workout_from_routine(uuid,uuid,uuid,uuid,text,date,text,uuid[]) TO authenticated;
