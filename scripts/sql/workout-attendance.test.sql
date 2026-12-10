BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','habit-link-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','habit-link-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Link A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Link B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.workout_exercise(id,owner_user_id,name) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','Remo');
INSERT INTO public.workout_routine(id,owner_user_id,name) VALUES('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000001','Espalda');
INSERT INTO public.workout_routine_item(id,owner_user_id,routine_id,exercise_id,position) VALUES('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000011',1);
INSERT INTO public.habit(id,owner_user_id,name,time_zone) VALUES('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000001','Gimnasio','UTC');
INSERT INTO public.life_area(id,owner_user_id,created_by_user_id,title) VALUES('019a0000-0000-7000-8000-000000000031','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Salud');
INSERT INTO public.goal(id,owner_user_id,created_by_user_id,life_area_id,title) VALUES('019a0000-0000-7000-8000-000000000032','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000031','Meta A'),('019a0000-0000-7000-8000-000000000033','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000031','Meta B');
INSERT INTO public.habit_goal_link(habit_id,goal_id,owner_user_id) VALUES('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000032','019a0000-0000-7000-8000-000000000001'),('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000033','019a0000-0000-7000-8000-000000000001');
DO $t$ BEGIN IF (SELECT count(*) FROM public.habit_goal_link)<>2 OR EXISTS(SELECT 1 FROM public.goal WHERE status<>'draft') THEN RAISE EXCEPTION 'Invalid relation effects';END IF;END $t$;
SELECT public.start_workout_from_routine('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000014','Sesión',(clock_timestamp() AT TIME ZONE 'UTC')::date,'UTC',ARRAY['019a0000-0000-7000-8000-000000000016'::uuid]);
SELECT public.start_workout_from_routine('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000014','Sesión',(clock_timestamp() AT TIME ZONE 'UTC')::date,'UTC',ARRAY['019a0000-0000-7000-8000-000000000016'::uuid]);
DO $t$ BEGIN
 IF (SELECT count(*) FROM public.workout_session)<>1 OR (SELECT count(*) FROM public.workout_session_exercise)<>1 OR EXISTS(SELECT 1 FROM public.habit_log) THEN RAISE EXCEPTION 'Duplicated session or habit';END IF;
 BEGIN
 PERFORM public.start_workout_from_routine('019a0000-0000-7000-8000-000000000017','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012',NULL,'Changed',(clock_timestamp() AT TIME ZONE 'UTC')::date,'UTC',ARRAY[]::uuid[]);
 RAISE EXCEPTION 'Stale routine accepted';EXCEPTION WHEN serialization_failure THEN NULL;END;
END $t$;
UPDATE public.workout_session SET status='completed' WHERE id='019a0000-0000-7000-8000-000000000015';
DO $att$ DECLARE a jsonb;b jsonb; BEGIN
 a:=public.confirm_workout_attendance('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000041');
 b:=public.confirm_workout_attendance('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000042');
 IF a->>'created'<>'true' OR b->>'created'<>'false' OR a->>'log_id' IS DISTINCT FROM b->>'log_id' OR (SELECT count(*) FROM public.habit_log)<>1 THEN RAISE EXCEPTION 'Attendance duplicated'; END IF;
 INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome) VALUES('019a0000-0000-7000-8000-000000000043','019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000001',(a->>'day')::date,2,'partial');
 b:=public.confirm_workout_attendance('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000044');
 IF b->>'outcome'<>'partial' OR b->>'created'<>'false' OR (SELECT count(*) FROM public.habit_log)<>2 THEN RAISE EXCEPTION 'Existing attendance overwritten'; END IF;
END $att$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $att$ BEGIN
 BEGIN
 PERFORM public.confirm_workout_attendance('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000045');
 RAISE EXCEPTION 'Cross owner attendance accepted'; EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $att$;
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.habit_goal_link) THEN RAISE EXCEPTION 'Cross-owner link read';END IF;
 BEGIN
 INSERT INTO public.habit_goal_link(habit_id,goal_id,owner_user_id) VALUES('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000032','019a0000-0000-7000-8000-000000000002');
 RAISE EXCEPTION 'Cross-owner habit link';EXCEPTION WHEN insufficient_privilege OR foreign_key_violation THEN NULL;END;
 BEGIN
 PERFORM public.start_workout_from_routine('019a0000-0000-7000-8000-000000000018','019a0000-0000-7000-8000-000000000001',NULL,NULL,'Other',(clock_timestamp() AT TIME ZONE 'UTC')::date,'UTC',ARRAY[]::uuid[]);
 RAISE EXCEPTION 'Cross-owner start accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $t$;
RESET ROLE;
ROLLBACK;
