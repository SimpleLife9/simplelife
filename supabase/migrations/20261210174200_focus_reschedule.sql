CREATE FUNCTION public.reschedule_focus_reminder(
  p_reminder_id uuid, p_replacement_id uuid, p_local_start timestamp, p_time_zone text
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog AS $body$
DECLARE
  previous public.focus_reminder%ROWTYPE;
BEGIN
  UPDATE public.focus_reminder SET cancelled_at = clock_timestamp()
  WHERE id = p_reminder_id AND cancelled_at IS NULL
  RETURNING * INTO previous;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reminder is unavailable' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.focus_reminder(id,owner_user_id,title,kind,local_start,time_zone,recurrence)
  VALUES (p_replacement_id,previous.owner_user_id,previous.title,previous.kind,
    p_local_start,p_time_zone,previous.recurrence);
  RETURN p_replacement_id;
END;
$body$;
REVOKE ALL ON FUNCTION public.reschedule_focus_reminder(uuid,uuid,timestamp,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reschedule_focus_reminder(uuid,uuid,timestamp,text) TO authenticated;
