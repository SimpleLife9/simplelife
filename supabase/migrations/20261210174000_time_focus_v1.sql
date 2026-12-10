-- SL09: private measured sessions and explicit in-app reminder acknowledgements.
CREATE TABLE public.focus_session(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 mode text NOT NULL CHECK(mode IN ('countdown','stopwatch','focus','break')),
 started_at timestamptz NOT NULL, ended_at timestamptz NOT NULL,
 elapsed_ms bigint NOT NULL CHECK(elapsed_ms>=0),
 outcome text NOT NULL CHECK(outcome IN ('completed','stopped')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(ended_at>=started_at AND elapsed_ms<=extract(epoch FROM (ended_at-started_at))*1000+1)
);
CREATE INDEX focus_session_owner_time ON public.focus_session(owner_user_id,ended_at DESC);
CREATE TABLE public.focus_reminder(
 id uuid PRIMARY KEY CHECK((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 160),
 kind text NOT NULL CHECK(kind IN ('alarm','reminder')),
 local_start timestamp NOT NULL, time_zone text NOT NULL,
 recurrence text NOT NULL CHECK(recurrence IN ('once','daily','weekly')),
 cancelled_at timestamptz,created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(owner_user_id,id)
);
CREATE INDEX focus_reminder_owner ON public.focus_reminder(owner_user_id) WHERE cancelled_at IS NULL;
CREATE TABLE public.focus_reminder_receipt(
 owner_user_id uuid NOT NULL,reminder_id uuid NOT NULL,occurrence_at timestamptz NOT NULL,
 acknowledged_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(reminder_id,occurrence_at),
 FOREIGN KEY(owner_user_id,reminder_id) REFERENCES public.focus_reminder(owner_user_id,id) ON DELETE CASCADE
);
CREATE TABLE public.focus_preference(
 owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
 focus_minutes integer NOT NULL DEFAULT 25 CHECK(focus_minutes BETWEEN 1 AND 1440),
 break_minutes integer NOT NULL DEFAULT 5 CHECK(break_minutes BETWEEN 1 AND 1440),
 show_in_app boolean NOT NULL DEFAULT true
);
CREATE FUNCTION private.validate_focus_reminder() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=NEW.time_zone) OR NEW.time_zone NOT LIKE '%/%' AND NEW.time_zone<>'UTC' THEN RAISE EXCEPTION 'Invalid IANA time zone' USING ERRCODE='23514'; END IF;
 IF TG_OP='UPDATE' THEN
  IF OLD.cancelled_at IS NOT NULL THEN RAISE EXCEPTION 'Reminder already cancelled' USING ERRCODE='23514'; END IF;
  NEW.cancelled_at:=clock_timestamp();
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_focus_reminder() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER focus_reminder_validate BEFORE INSERT OR UPDATE ON public.focus_reminder FOR EACH ROW EXECUTE FUNCTION private.validate_focus_reminder();
ALTER TABLE public.focus_session ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.focus_session FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.focus_session TO authenticated;
CREATE POLICY focus_session_read ON public.focus_session FOR SELECT TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_session_insert ON public.focus_session FOR INSERT TO authenticated WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.focus_reminder ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.focus_reminder FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.focus_reminder TO authenticated;
CREATE POLICY focus_reminder_read ON public.focus_reminder FOR SELECT TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_reminder_insert ON public.focus_reminder FOR INSERT TO authenticated WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_reminder_update ON public.focus_reminder FOR UPDATE TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.focus_reminder_receipt ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.focus_reminder_receipt FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.focus_reminder_receipt TO authenticated;
CREATE POLICY focus_reminder_receipt_read ON public.focus_reminder_receipt FOR SELECT TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_reminder_receipt_insert ON public.focus_reminder_receipt FOR INSERT TO authenticated WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.focus_preference ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.focus_preference FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.focus_preference TO authenticated;
CREATE POLICY focus_preference_read ON public.focus_preference FOR SELECT TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_preference_insert ON public.focus_preference FOR INSERT TO authenticated WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY focus_preference_update ON public.focus_preference FOR UPDATE TO authenticated USING(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,mode,started_at,ended_at,elapsed_ms,outcome) ON public.focus_session TO authenticated;
GRANT INSERT(id,owner_user_id,title,kind,local_start,time_zone,recurrence), UPDATE(cancelled_at) ON public.focus_reminder TO authenticated;
GRANT INSERT(owner_user_id,reminder_id,occurrence_at) ON public.focus_reminder_receipt TO authenticated;
GRANT INSERT(owner_user_id,focus_minutes,break_minutes,show_in_app), UPDATE(focus_minutes,break_minutes,show_in_app) ON public.focus_preference TO authenticated;
-- A once-only reminder remains due until acknowledged. Recurring reminders expose the last seven local dates.
-- PostgreSQL resolves ambiguous/nonexistent local times with its time-zone rules; no exact native alarm guarantee.
CREATE VIEW public.focus_due_occurrence WITH(security_invoker=true) AS
SELECT r.id AS reminder_id,r.owner_user_id,r.title,r.kind,r.time_zone,occ.occurrence_at,receipt.acknowledged_at
FROM public.focus_reminder r
CROSS JOIN LATERAL (
 SELECT CASE WHEN r.recurrence='once' THEN r.local_start ELSE
 ((CURRENT_TIMESTAMP AT TIME ZONE r.time_zone)::date - n.day_offset)+r.local_start::time END AS local_occurrence
 FROM generate_series(0,6) AS n(day_offset)
 WHERE r.recurrence<>'once' OR n.day_offset=0
) AS candidate
CROSS JOIN LATERAL(SELECT candidate.local_occurrence AT TIME ZONE r.time_zone AS occurrence_at) AS occ
LEFT JOIN public.focus_reminder_receipt receipt ON receipt.reminder_id=r.id AND receipt.occurrence_at=occ.occurrence_at
WHERE r.cancelled_at IS NULL AND candidate.local_occurrence>=r.local_start AND occ.occurrence_at<=CURRENT_TIMESTAMP
 AND (r.recurrence<>'weekly' OR extract(isodow FROM candidate.local_occurrence)=extract(isodow FROM r.local_start));
REVOKE ALL ON public.focus_due_occurrence FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.focus_due_occurrence TO authenticated;
CREATE FUNCTION private.validate_focus_receipt() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE reminder_id=NEW.reminder_id AND owner_user_id=NEW.owner_user_id AND occurrence_at=NEW.occurrence_at) THEN
 RAISE EXCEPTION 'Occurrence unavailable' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.validate_focus_receipt() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER focus_receipt_validate BEFORE INSERT ON public.focus_reminder_receipt FOR EACH ROW EXECUTE FUNCTION private.validate_focus_receipt();
