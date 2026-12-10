-- SL-04: explicit attendance from a completed linked session, never overwrite a daily record.
CREATE FUNCTION public.confirm_workout_attendance(p_session uuid,p_log_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s public.workout_session%ROWTYPE; h public.habit%ROWTYPE; l public.habit_log%ROWTYPE; d date; created boolean:=false;
BEGIN
 SELECT * INTO s FROM public.workout_session WHERE id=p_session AND status='completed' AND habit_id IS NOT NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Completed linked session unavailable' USING ERRCODE='42501'; END IF;
 SELECT * INTO h FROM public.habit WHERE id=s.habit_id AND owner_user_id=s.owner_user_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Habit unavailable' USING ERRCODE='42501'; END IF;
 -- Session date is the actual recorded date in the session zone, not finish time.
 IF s.time_zone=h.time_zone THEN d:=s.session_date;
 ELSE d:=(s.started_at AT TIME ZONE h.time_zone)::date; END IF;
 SELECT * INTO l FROM public.habit_log WHERE habit_id=h.id AND owner_user_id=h.owner_user_id AND day=d ORDER BY revision DESC LIMIT 1;
 IF NOT FOUND THEN
  INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome)
  VALUES(p_log_id,h.id,h.owner_user_id,d,1,'done')
  ON CONFLICT(habit_id,owner_user_id,day,revision) DO NOTHING RETURNING * INTO l;
  created:=FOUND;
  IF NOT created THEN
   SELECT * INTO l FROM public.habit_log WHERE habit_id=h.id AND owner_user_id=h.owner_user_id AND day=d ORDER BY revision DESC LIMIT 1;
  END IF;
 END IF;
 IF l.id IS NULL THEN RAISE EXCEPTION 'Observation could not be verified' USING ERRCODE='40001'; END IF;
 RETURN jsonb_build_object('day',d,'habit_id',h.id,'log_id',l.id,'outcome',l.outcome,'created',created);
END $f$;
REVOKE ALL ON FUNCTION public.confirm_workout_attendance(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.confirm_workout_attendance(uuid,uuid) TO authenticated;
