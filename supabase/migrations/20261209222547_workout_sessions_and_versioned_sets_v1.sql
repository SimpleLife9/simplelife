-- SL-04: actual training evidence, independent of tasks and habit attendance.
CREATE TABLE public.workout_exercise(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 name text NOT NULL CHECK(char_length(btrim(name)) BETWEEN 1 AND 160),
 muscle_group text CHECK(char_length(muscle_group)<=100),
 description text CHECK(char_length(description)<=2000),
 archived_at timestamptz, created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id)
);
CREATE TABLE public.workout_routine(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 name text NOT NULL CHECK(char_length(btrim(name)) BETWEEN 1 AND 160),
 description text CHECK(char_length(description)<=2000), archived_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id)
);
CREATE TABLE public.workout_routine_item(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 routine_id uuid NOT NULL, exercise_id uuid NOT NULL,
 position integer NOT NULL CHECK(position BETWEEN 1 AND 500),
 suggested_sets integer CHECK(suggested_sets BETWEEN 1 AND 100),
 suggested_reps integer CHECK(suggested_reps BETWEEN 1 AND 10000),
 archived_at timestamptz, created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id),
 FOREIGN KEY(routine_id,owner_user_id) REFERENCES public.workout_routine(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(exercise_id,owner_user_id) REFERENCES public.workout_exercise(id,owner_user_id) ON DELETE CASCADE
);
CREATE UNIQUE INDEX workout_routine_item_position_active ON public.workout_routine_item(routine_id,position) WHERE archived_at IS NULL;
CREATE TABLE public.workout_session(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
 routine_id uuid, habit_id uuid, title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 160),
 session_date date NOT NULL, time_zone text NOT NULL,
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','completed','cancelled')),
 notes text CHECK(char_length(notes)<=4000),
 started_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 finished_at timestamptz, updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id),
 FOREIGN KEY(routine_id,owner_user_id) REFERENCES public.workout_routine(id,owner_user_id) ON DELETE SET NULL(routine_id),
 FOREIGN KEY(habit_id,owner_user_id) REFERENCES public.habit(id,owner_user_id) ON DELETE SET NULL(habit_id),
 CHECK((status='active')=(finished_at IS NULL))
);
CREATE TABLE public.workout_session_exercise(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE, session_id uuid NOT NULL, exercise_id uuid NOT NULL,
 exercise_name text NOT NULL CHECK(char_length(btrim(exercise_name)) BETWEEN 1 AND 160),
 muscle_group text CHECK(char_length(muscle_group)<=100),
 position integer NOT NULL CHECK(position BETWEEN 1 AND 500),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(id,owner_user_id), UNIQUE(session_id,position),
 FOREIGN KEY(session_id,owner_user_id) REFERENCES public.workout_session(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(exercise_id,owner_user_id) REFERENCES public.workout_exercise(id,owner_user_id) ON DELETE CASCADE
);
CREATE TABLE public.workout_set_log(
 id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128), owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE, session_exercise_id uuid NOT NULL,
 set_number integer NOT NULL CHECK(set_number BETWEEN 1 AND 500),
 revision integer NOT NULL CHECK(revision>=1),
 previous_revision integer GENERATED ALWAYS AS(CASE WHEN revision>1 THEN revision-1 ELSE NULL END) STORED,
 status text NOT NULL DEFAULT 'recorded' CHECK(status IN('recorded','void')),
 reps integer CHECK(reps BETWEEN 0 AND 10000),
 load_value numeric(12,3) CHECK(load_value>=0 AND load_value<=100000),
 load_unit text CHECK(load_unit IN('kg','lb')),
 load_kind text CHECK(load_kind IN('external','bodyweight','unknown')),
 notes text CHECK(char_length(notes)<=1000),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(session_exercise_id,owner_user_id,set_number,revision),
 FOREIGN KEY(session_exercise_id,owner_user_id) REFERENCES public.workout_session_exercise(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(session_exercise_id,owner_user_id,set_number,previous_revision) REFERENCES public.workout_set_log(session_exercise_id,owner_user_id,set_number,revision) ON DELETE CASCADE,
 CHECK((status='void' AND reps IS NULL AND load_kind IS NULL AND load_value IS NULL AND load_unit IS NULL) OR (status='recorded' AND reps IS NOT NULL AND load_kind IS NOT NULL AND ((load_kind='external' AND load_value IS NOT NULL AND load_unit IS NOT NULL) OR(load_kind IN('bodyweight','unknown') AND load_value IS NULL AND load_unit IS NULL))))
);
CREATE INDEX workout_session_owner_date_idx ON public.workout_session(owner_user_id,session_date);
CREATE INDEX workout_set_log_owner_idx ON public.workout_set_log(owner_user_id,session_exercise_id);
CREATE INDEX workout_session_exercise_owner_idx ON public.workout_session_exercise(owner_user_id,session_id);
ALTER TABLE public.workout_exercise ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_exercise FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_exercise TO authenticated;
CREATE POLICY workout_exercise_read ON public.workout_exercise FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_exercise_insert ON public.workout_exercise FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.workout_routine ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_routine FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_routine TO authenticated;
CREATE POLICY workout_routine_read ON public.workout_routine FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_routine_insert ON public.workout_routine FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.workout_routine_item ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_routine_item FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_routine_item TO authenticated;
CREATE POLICY workout_routine_item_read ON public.workout_routine_item FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_routine_item_insert ON public.workout_routine_item FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.workout_session ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_session FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_session TO authenticated;
CREATE POLICY workout_session_read ON public.workout_session FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_session_insert ON public.workout_session FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.workout_session_exercise ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_session_exercise FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_session_exercise TO authenticated;
CREATE POLICY workout_session_exercise_read ON public.workout_session_exercise FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_session_exercise_insert ON public.workout_session_exercise FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
ALTER TABLE public.workout_set_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.workout_set_log FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.workout_set_log TO authenticated;
CREATE POLICY workout_set_log_read ON public.workout_set_log FOR SELECT TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE POLICY workout_set_log_insert ON public.workout_set_log FOR INSERT TO authenticated WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,name,muscle_group,description), UPDATE(name,muscle_group,description,archived_at) ON public.workout_exercise TO authenticated;
CREATE POLICY workout_exercise_update ON public.workout_exercise FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,name,description), UPDATE(name,description,archived_at) ON public.workout_routine TO authenticated;
CREATE POLICY workout_routine_update ON public.workout_routine FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,routine_id,exercise_id,position,suggested_sets,suggested_reps), UPDATE(position,suggested_sets,suggested_reps,archived_at) ON public.workout_routine_item TO authenticated;
CREATE POLICY workout_routine_item_update ON public.workout_routine_item FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,routine_id,habit_id,title,session_date,time_zone,notes), UPDATE(title,notes,status) ON public.workout_session TO authenticated;
CREATE POLICY workout_session_update ON public.workout_session FOR UPDATE TO authenticated USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')) WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
GRANT INSERT(id,owner_user_id,session_id,exercise_id,position) ON public.workout_session_exercise TO authenticated;
GRANT INSERT(id,owner_user_id,session_exercise_id,set_number,revision,status,reps,load_value,load_unit,load_kind,notes) ON public.workout_set_log TO authenticated;
CREATE FUNCTION private.workout_session_state() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_timezone_names WHERE name=NEW.time_zone) OR NEW.session_date>(clock_timestamp() AT TIME ZONE NEW.time_zone)::date THEN RAISE EXCEPTION 'Invalid session date or timezone' USING ERRCODE='22023'; END IF;
 IF TG_OP='UPDATE' THEN
  IF OLD.status<>'active' AND NEW.status IS DISTINCT FROM OLD.status THEN RAISE EXCEPTION 'Finished session cannot transition' USING ERRCODE='22023'; END IF;
  IF OLD.status='active' AND NEW.status<>'active' THEN NEW.finished_at:=clock_timestamp();END IF;
  NEW.updated_at:=clock_timestamp();
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.workout_session_state() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER workout_session_state BEFORE INSERT OR UPDATE ON public.workout_session FOR EACH ROW EXECUTE FUNCTION private.workout_session_state();
CREATE FUNCTION private.workout_snapshot_exercise() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
DECLARE e public.workout_exercise%ROWTYPE;s public.workout_session%ROWTYPE;
BEGIN
 SELECT * INTO s FROM public.workout_session WHERE id=NEW.session_id AND owner_user_id=NEW.owner_user_id FOR SHARE;
 IF NOT FOUND OR s.status<>'active' THEN RAISE EXCEPTION 'Session unavailable or closed' USING ERRCODE='42501';END IF;
 SELECT * INTO e FROM public.workout_exercise WHERE id=NEW.exercise_id AND owner_user_id=NEW.owner_user_id AND archived_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Exercise unavailable' USING ERRCODE='42501';END IF;
 NEW.exercise_name:=e.name;NEW.muscle_group:=e.muscle_group;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.workout_snapshot_exercise() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER workout_snapshot_exercise BEFORE INSERT ON public.workout_session_exercise FOR EACH ROW EXECUTE FUNCTION private.workout_snapshot_exercise();
CREATE FUNCTION private.workout_validate_set() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
DECLARE v_status text;
BEGIN
 SELECT s.status INTO v_status FROM public.workout_session_exercise e JOIN public.workout_session s ON s.id=e.session_id AND s.owner_user_id=e.owner_user_id WHERE e.id=NEW.session_exercise_id AND e.owner_user_id=NEW.owner_user_id FOR SHARE OF s;
 IF NOT FOUND OR v_status<>'active' THEN RAISE EXCEPTION 'Session unavailable or closed' USING ERRCODE='42501';END IF;
 IF NEW.status='void' AND NEW.revision=1 THEN RAISE EXCEPTION 'Cannot void an unrecorded set' USING ERRCODE='22023';END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION private.workout_validate_set() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER workout_validate_set BEFORE INSERT ON public.workout_set_log FOR EACH ROW EXECUTE FUNCTION private.workout_validate_set();
