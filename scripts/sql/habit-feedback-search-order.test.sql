BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','phase4-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','phase4-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.habit(id,owner_user_id,name,time_zone) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','Needle hábito','UTC');
INSERT INTO public.habit_pattern_feedback(habit_id,owner_user_id,habit_version,pattern_key,decision) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001',1,'difficulty-v1','dismissed');
INSERT INTO public.workout_exercise(id,owner_user_id,name) VALUES('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000001','Needle ejercicio');
INSERT INTO public.workout_routine(id,owner_user_id,name) VALUES('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001','Needle rutina');
INSERT INTO public.workout_routine_item(id,owner_user_id,routine_id,exercise_id,position) VALUES
('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000012',1),
('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000012',2);
SELECT public.reorder_workout_routine('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001',ARRAY['019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000015']::uuid[],ARRAY['019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000014']::uuid[]);
DO $t$ BEGIN
 IF (SELECT position FROM public.workout_routine_item WHERE id='019a0000-0000-7000-8000-000000000014')<>2 OR (SELECT count(*) FROM public.search_personal_records('Needle'))<>3 THEN RAISE EXCEPTION 'Reorder or search failed';END IF;
 BEGIN
 PERFORM public.reorder_workout_routine('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001',ARRAY['019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000015']::uuid[],ARRAY['019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000014']::uuid[]);
 RAISE EXCEPTION 'Stale reorder accepted';EXCEPTION WHEN serialization_failure THEN NULL;END;
END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.habit_pattern_feedback) OR EXISTS(SELECT 1 FROM public.search_personal_records('Needle')) THEN RAISE EXCEPTION 'Cross-owner private data';END IF;
END $t$;
RESET ROLE;
ROLLBACK;