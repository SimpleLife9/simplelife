-- Transaction-scoped two-identity checks for append-only daily plans.
BEGIN;
INSERT INTO auth.users (id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','daily-plan-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','daily-plan-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Plan A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Plan B');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES
('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Plan A task','todo','America/Havana'),
('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000002','Plan B task','todo','America/Havana');
DO $$ BEGIN
 IF has_table_privilege('anon','public.daily_plan_decision','SELECT') OR has_any_column_privilege('anon','public.daily_plan_decision','INSERT') OR has_any_column_privilege('authenticated','public.daily_plan_decision','UPDATE') OR has_table_privilege('authenticated','public.daily_plan_decision','DELETE') OR has_column_privilege('authenticated','public.daily_plan_decision','created_at','INSERT') THEN RAISE EXCEPTION 'Unexpected daily plan permissions'; END IF;
END $$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision,focus_task_id,capacity_minutes) VALUES
('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000001','2026-12-09',1,'accepted','019a0000-0000-7000-8000-000000000011',60);
DO $$ BEGIN
 BEGIN
 INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision,focus_task_id) VALUES ('019a0000-0000-7000-8000-000000000102','019a0000-0000-7000-8000-000000000001','2026-12-09',2,'accepted','019a0000-0000-7000-8000-000000000012');
 RAISE EXCEPTION 'Cross-owner task accepted';
 EXCEPTION WHEN insufficient_privilege OR foreign_key_violation THEN NULL; END;
 BEGIN
 INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision) VALUES ('019a0000-0000-7000-8000-000000000103','019a0000-0000-7000-8000-000000000001','2026-12-09',3,'closed');
 RAISE EXCEPTION 'Skipped revision accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN
 INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision) VALUES ('019a0000-0000-7000-8000-000000000104','019a0000-0000-7000-8000-000000000002','2026-12-09',1,'rest');
 RAISE EXCEPTION 'Cross-owner plan accepted';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision) VALUES ('019a0000-0000-7000-8000-000000000105','019a0000-0000-7000-8000-000000000001','2026-12-09',2,'closed');
DO $$ BEGIN
 BEGIN
 INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision) VALUES ('019a0000-0000-7000-8000-000000000106','019a0000-0000-7000-8000-000000000001','2026-12-09',2,'rest');
 RAISE EXCEPTION 'Concurrent revision accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 IF (SELECT count(*) FROM public.daily_plan_decision)<>2 THEN RAISE EXCEPTION 'Expected two owner A decisions'; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.daily_plan_decision) THEN RAISE EXCEPTION 'Cross-owner read'; END IF; END $$;
RESET ROLE;
DO $$ BEGIN
 IF (SELECT status FROM public.task WHERE id='019a0000-0000-7000-8000-000000000011') IS DISTINCT FROM 'todo' THEN RAISE EXCEPTION 'Plan decision changed task'; END IF;
END $$;
ROLLBACK;
