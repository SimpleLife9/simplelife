-- SL-04: independent habits, versioned frequency and append-only daily observations.
CREATE TABLE public.habit (
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 area_id uuid,
 name text NOT NULL CHECK(char_length(btrim(name)) BETWEEN 1 AND 160),
 description text CHECK(char_length(description)<=2000),
 status text NOT NULL DEFAULT 'active' CHECK(status IN ('active','paused','retired')),
 weekdays smallint[] NOT NULL DEFAULT ARRAY[1,2,3,4,5,6,7]::smallint[] CHECK(cardinality(weekdays) BETWEEN 1 AND 7 AND weekdays <@ ARRAY[1,2,3,4,5,6,7]::smallint[] AND array_position(weekdays,NULL) IS NULL),
 quantity_target numeric(12,3) CHECK(quantity_target>0 AND quantity_target<1000000000),
 quantity_unit text CHECK(char_length(btrim(quantity_unit)) BETWEEN 1 AND 30),
 duration_target_minutes integer CHECK(duration_target_minutes BETWEEN 1 AND 1440),
 preferred_time time,
 reminder_enabled boolean NOT NULL DEFAULT false,
 difficulty smallint CHECK(difficulty BETWEEN 1 AND 5),
 time_zone text NOT NULL,
 version integer NOT NULL DEFAULT 1 CHECK(version>=1),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id),
 FOREIGN KEY(area_id,owner_user_id) REFERENCES public.life_area(id,owner_user_id) ON DELETE SET NULL(area_id),
 CHECK((quantity_target IS NULL)=(quantity_unit IS NULL)),
 CHECK(NOT reminder_enabled OR preferred_time IS NOT NULL)
);
CREATE TABLE public.habit_revision (
 habit_id uuid NOT NULL, owner_user_id uuid NOT NULL, version integer NOT NULL,
 effective_on date NOT NULL, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 snapshot jsonb NOT NULL,
 PRIMARY KEY(habit_id,version), UNIQUE(habit_id,owner_user_id,version),
 FOREIGN KEY(habit_id,owner_user_id) REFERENCES public.habit(id,owner_user_id) ON DELETE CASCADE
);
CREATE TABLE public.habit_log (
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
 habit_id uuid NOT NULL, owner_user_id uuid NOT NULL, day date NOT NULL,
 revision integer NOT NULL CHECK(revision>=1),
 previous_revision integer GENERATED ALWAYS AS(CASE WHEN revision>1 THEN revision-1 ELSE NULL END) STORED,
 habit_version integer NOT NULL,
 scheduled boolean NOT NULL,
 outcome text NOT NULL CHECK(outcome IN ('done','partial','missed','exception','not_scheduled')),
 quantity numeric(12,3) CHECK(quantity>=0 AND quantity<1000000000),
 duration_minutes integer CHECK(duration_minutes BETWEEN 0 AND 1440),
 difficulty smallint CHECK(difficulty BETWEEN 1 AND 5),
 note text CHECK(char_length(note)<=1000),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(habit_id,owner_user_id,day,revision),
 FOREIGN KEY(habit_id,owner_user_id,habit_version) REFERENCES public.habit_revision(habit_id,owner_user_id,version) ON DELETE CASCADE,
 FOREIGN KEY(habit_id,owner_user_id,day,previous_revision) REFERENCES public.habit_log(habit_id,owner_user_id,day,revision) ON DELETE CASCADE,
 CHECK(outcome<>'not_scheduled' OR NOT scheduled),
 CHECK(outcome NOT IN ('missed','exception','not_scheduled') OR (quantity IS NULL AND duration_minutes IS NULL))
);
CREATE INDEX habit_owner_idx ON public.habit(owner_user_id);
CREATE INDEX habit_revision_owner_day_idx ON public.habit_revision(owner_user_id,effective_on);
CREATE INDEX habit_log_owner_day_idx ON public.habit_log(owner_user_id,day);
ALTER TABLE public.habit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_revision ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.habit,public.habit_revision,public.habit_log FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.habit,public.habit_revision,public.habit_log TO authenticated;
GRANT INSERT(id,owner_user_id,area_id,name,description,status,weekdays,quantity_target,quantity_unit,duration_target_minutes,preferred_time,reminder_enabled,difficulty,time_zone),UPDATE(area_id,name,description,status,weekdays,quantity_target,quantity_unit,duration_target_minutes,preferred_time,reminder_enabled,difficulty) ON public.habit TO authenticated;
GRANT INSERT(id,habit_id,owner_user_id,day,revision,outcome,quantity,duration_minutes,difficulty,note) ON public.habit_log TO authenticated;
CREATE POLICY habit_read ON public.habit FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_create ON public.habit FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_update ON public.habit FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_revision_read ON public.habit_revision FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_log_read ON public.habit_log FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY habit_log_create ON public.habit_log FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE FUNCTION private.habit_validate_version() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=NEW.time_zone) THEN RAISE EXCEPTION 'Invalid habit timezone' USING ERRCODE='22023'; END IF;
 IF cardinality(NEW.weekdays)<>(SELECT count(DISTINCT x) FROM unnest(NEW.weekdays) AS x) THEN RAISE EXCEPTION 'Duplicate weekdays' USING ERRCODE='22023'; END IF;
 IF TG_OP='UPDATE' THEN NEW.version:=OLD.version+1;NEW.updated_at:=clock_timestamp();END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.habit_validate_version() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER habit_validate_version BEFORE INSERT OR UPDATE ON public.habit FOR EACH ROW EXECUTE FUNCTION private.habit_validate_version();
CREATE FUNCTION private.habit_capture_revision() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 INSERT INTO public.habit_revision(habit_id,owner_user_id,version,effective_on,snapshot)
 VALUES(NEW.id,NEW.owner_user_id,NEW.version,(clock_timestamp() AT TIME ZONE NEW.time_zone)::date,to_jsonb(NEW));
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.habit_capture_revision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER habit_capture_revision AFTER INSERT OR UPDATE ON public.habit FOR EACH ROW EXECUTE FUNCTION private.habit_capture_revision();
CREATE FUNCTION private.habit_log_snapshot() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
DECLARE h public.habit%ROWTYPE;r public.habit_revision%ROWTYPE;old_log public.habit_log%ROWTYPE;
BEGIN
 SELECT * INTO h FROM public.habit WHERE id=NEW.habit_id AND owner_user_id=NEW.owner_user_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Habit unavailable' USING ERRCODE='42501';END IF;
 IF NEW.day>(clock_timestamp() AT TIME ZONE h.time_zone)::date THEN RAISE EXCEPTION 'Future observation' USING ERRCODE='22023';END IF;
 IF NEW.revision>1 THEN
  SELECT * INTO old_log FROM public.habit_log WHERE habit_id=NEW.habit_id AND owner_user_id=NEW.owner_user_id AND day=NEW.day AND revision=NEW.revision-1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Missing prior observation' USING ERRCODE='23503';END IF;
  NEW.habit_version:=old_log.habit_version;NEW.scheduled:=old_log.scheduled;
 ELSE
  SELECT * INTO r FROM public.habit_revision WHERE habit_id=NEW.habit_id AND owner_user_id=NEW.owner_user_id AND effective_on<=NEW.day ORDER BY effective_on DESC,version DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Habit did not exist' USING ERRCODE='22023';END IF;
  NEW.habit_version:=r.version;
  NEW.scheduled:=r.snapshot->>'status'='active' AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(r.snapshot->'weekdays') AS x WHERE x::integer=extract(isodow FROM NEW.day)::integer);
 END IF;
 IF NEW.outcome='missed' AND NOT NEW.scheduled THEN RAISE EXCEPTION 'No scheduled habit to miss' USING ERRCODE='22023';END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.habit_log_snapshot() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER habit_log_snapshot BEFORE INSERT ON public.habit_log FOR EACH ROW EXECUTE FUNCTION private.habit_log_snapshot();
