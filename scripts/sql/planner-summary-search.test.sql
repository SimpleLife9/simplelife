BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','planner-summary-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','planner-summary-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Summary A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Summary B');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES
('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Search needle A','todo','America/Havana'),
('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000002','Search needle B','todo','America/Havana');
DO $t$ BEGIN
 IF has_function_privilege('authenticated','private.refresh_planner_day_summaries(timestamptz)','EXECUTE') OR has_function_privilege('anon','public.search_personal_records(text,integer)','EXECUTE') OR has_any_column_privilege('authenticated','public.planner_day_summary','INSERT') OR has_any_column_privilege('authenticated','public.planner_day_summary','UPDATE') THEN RAISE EXCEPTION 'Unsafe grants'; END IF;
END $t$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.planner_day_setting(owner_user_id,close_time,auto_replan) VALUES('019a0000-0000-7000-8000-000000000001','00:00',false);
DO $t$ BEGIN
 IF (SELECT count(*) FROM public.search_personal_records('Search needle'))<>1 OR NOT EXISTS(SELECT 1 FROM public.search_personal_records('Search needle') WHERE title='Search needle A') THEN RAISE EXCEPTION 'Search owner isolation failed'; END IF;
 IF EXISTS(SELECT 1 FROM public.search_personal_records('%')) THEN RAISE EXCEPTION 'Invalid search accepted'; END IF;
END $t$;
RESET ROLE;
SELECT private.refresh_planner_day_summaries(clock_timestamp());
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
DO $t$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.planner_day_summary WHERE pending_tasks=1 AND completed_tasks=0 AND NOT manually_closed) THEN RAISE EXCEPTION 'Automatic summary missing'; END IF;
END $t$;
INSERT INTO public.daily_plan_decision(id,owner_user_id,plan_date,revision,decision)
VALUES('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000001',(clock_timestamp() AT TIME ZONE 'America/Havana')::date,1,'closed');
DO $t$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.planner_day_summary WHERE manually_closed) THEN RAISE EXCEPTION 'Manual summary missing'; END IF;
 IF (SELECT status FROM public.task WHERE id='019a0000-0000-7000-8000-000000000011')<>'todo' THEN RAISE EXCEPTION 'Summary changed task'; END IF;
END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.planner_day_summary) OR EXISTS(SELECT 1 FROM public.planner_day_setting) THEN RAISE EXCEPTION 'Cross-owner summary'; END IF;
 IF (SELECT count(*) FROM public.search_personal_records('Search needle'))<>1 OR NOT EXISTS(SELECT 1 FROM public.search_personal_records('Search needle') WHERE title='Search needle B') THEN RAISE EXCEPTION 'Search B isolation'; END IF;
END $t$;
RESET ROLE;
ROLLBACK;
