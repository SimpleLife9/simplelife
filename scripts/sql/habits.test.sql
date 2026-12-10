BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','habit-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','habit-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Habit A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Habit B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.habit(id,owner_user_id,name,time_zone,quantity_target,quantity_unit) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','Leer','UTC',10,'páginas');
INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome,quantity) VALUES('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001',(clock_timestamp() AT TIME ZONE 'UTC')::date,1,'partial',5);
UPDATE public.habit SET status='paused' WHERE id='019a0000-0000-7000-8000-000000000011' AND version=1;
INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome,quantity) VALUES('019a0000-0000-7000-8000-000000000102','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001',(clock_timestamp() AT TIME ZONE 'UTC')::date,2,'done',10);
DO $t$ BEGIN
 IF (SELECT count(*) FROM public.habit_revision)<>2 OR (SELECT count(*) FROM public.habit_log WHERE scheduled AND habit_version=1)<>2 THEN RAISE EXCEPTION 'History changed'; END IF;
 BEGIN
 INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome) VALUES('019a0000-0000-7000-8000-000000000103','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001',(clock_timestamp() AT TIME ZONE 'UTC')::date,2,'exception');
 RAISE EXCEPTION 'Duplicate revision accepted'; EXCEPTION WHEN unique_violation THEN NULL; END;
END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.habit) OR EXISTS(SELECT 1 FROM public.habit_revision) OR EXISTS(SELECT 1 FROM public.habit_log) THEN RAISE EXCEPTION 'Cross-owner read';END IF;
 BEGIN
 INSERT INTO public.habit_log(id,habit_id,owner_user_id,day,revision,outcome) VALUES('019a0000-0000-7000-8000-000000000104','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000002',(clock_timestamp() AT TIME ZONE 'UTC')::date,1,'done');
 RAISE EXCEPTION 'Cross-owner write'; EXCEPTION WHEN insufficient_privilege OR foreign_key_violation THEN NULL; END;
END $t$;
RESET ROLE;
DO $t$ BEGIN
 IF has_table_privilege('anon','public.habit','SELECT') OR has_any_column_privilege('authenticated','public.habit_log','UPDATE') OR has_any_column_privilege('authenticated','public.habit_revision','INSERT') THEN RAISE EXCEPTION 'Unsafe grants';END IF;
END $t$;
ROLLBACK;
