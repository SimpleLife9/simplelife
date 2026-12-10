BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','training-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','training-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Training A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Training B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.workout_exercise(id,owner_user_id,name,muscle_group) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','Remo','Espalda');
INSERT INTO public.workout_routine(id,owner_user_id,name) VALUES('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000001','Espalda');
INSERT INTO public.workout_routine_item(id,owner_user_id,routine_id,exercise_id,position) VALUES('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000011',1);
INSERT INTO public.workout_session(id,owner_user_id,routine_id,title,session_date,time_zone) VALUES('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','Sesión A',(clock_timestamp() AT TIME ZONE 'UTC')::date,'UTC');
INSERT INTO public.workout_session_exercise(id,owner_user_id,session_id,exercise_id,position) VALUES('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000011',1);
INSERT INTO public.workout_set_log(id,owner_user_id,session_exercise_id,set_number,revision,reps,load_kind,load_value,load_unit) VALUES
('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015',1,1,10,'external',20,'kg'),
('019a0000-0000-7000-8000-000000000102','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015',2,1,8,'external',25,'kg'),
('019a0000-0000-7000-8000-000000000103','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015',2,2,9,'external',25,'kg');
UPDATE public.workout_exercise SET name='Remo editado' WHERE id='019a0000-0000-7000-8000-000000000011';
UPDATE public.workout_session SET status='completed' WHERE id='019a0000-0000-7000-8000-000000000014';
DO $t$ BEGIN
 IF (SELECT exercise_name FROM public.workout_session_exercise)<>'Remo' OR (SELECT count(*) FROM public.workout_set_log)<>3 OR NOT EXISTS(SELECT 1 FROM public.workout_session WHERE finished_at IS NOT NULL) THEN RAISE EXCEPTION 'Training history missing';END IF;
 BEGIN
 INSERT INTO public.workout_set_log(id,owner_user_id,session_exercise_id,set_number,revision,reps,load_kind) VALUES('019a0000-0000-7000-8000-000000000104','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015',3,1,10,'unknown');
 RAISE EXCEPTION 'Closed session accepted new set';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 IF has_any_column_privilege('authenticated','public.workout_set_log','UPDATE') OR has_table_privilege('anon','public.workout_set_log','SELECT') THEN RAISE EXCEPTION 'Unsafe set grants'; END IF;
END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.workout_session) OR EXISTS(SELECT 1 FROM public.workout_set_log) OR EXISTS(SELECT 1 FROM public.workout_exercise) THEN RAISE EXCEPTION 'Cross-owner read';END IF;
 BEGIN
 INSERT INTO public.workout_routine_item(id,owner_user_id,routine_id,exercise_id,position) VALUES('019a0000-0000-7000-8000-000000000105','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000011',2);
 RAISE EXCEPTION 'Cross-owner relation accepted';EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN NULL;END;
END $t$;
RESET ROLE;
ROLLBACK;