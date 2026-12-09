BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','milestone-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','milestone-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Milestone A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Milestone B');
INSERT INTO public.project(id,owner_user_id,created_by_user_id,name,status) VALUES
('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Project A','active'),
('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000002','Project B','active');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.project_milestone(id,owner_user_id,project_id,title) VALUES('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000011','Milestone needle A');
UPDATE public.project_milestone SET status='achieved' WHERE id='019a0000-0000-7000-8000-000000000101';
DO $t$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.project_milestone WHERE status='achieved' AND achieved_at IS NOT NULL) THEN RAISE EXCEPTION 'Milestone result missing'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.search_personal_records('Milestone needle') WHERE kind='milestone' AND title='Milestone needle A') THEN RAISE EXCEPTION 'Milestone search missing'; END IF;
 BEGIN
 INSERT INTO public.project_milestone(id,owner_user_id,project_id,title) VALUES('019a0000-0000-7000-8000-000000000102','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000012','Cross owner');
 RAISE EXCEPTION 'Cross owner milestone accepted';
 EXCEPTION WHEN insufficient_privilege OR foreign_key_violation THEN NULL; END;
END $t$;
INSERT INTO public.planner_day_setting(owner_user_id,preferred_capacity_minutes) VALUES('019a0000-0000-7000-8000-000000000001',60);
UPDATE public.planner_day_setting SET preferred_capacity_minutes=90,dismissed_capacity_minutes=120 WHERE owner_user_id='019a0000-0000-7000-8000-000000000001';
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.project_milestone) OR EXISTS(SELECT 1 FROM public.search_personal_records('Milestone needle')) OR EXISTS(SELECT 1 FROM public.planner_day_setting) THEN RAISE EXCEPTION 'Cross-owner read'; END IF;
END $t$;
RESET ROLE;
ROLLBACK;
