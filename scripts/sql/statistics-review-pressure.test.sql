BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','progress-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','progress-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Graph A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Graph B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
INSERT INTO public.life_area(id,owner_user_id,created_by_user_id,title) VALUES('019a0000-0000-7000-8000-000000000010','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Área');
INSERT INTO public.goal(id,owner_user_id,created_by_user_id,life_area_id,title) VALUES('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000010','Meta');
INSERT INTO public.subgoal(id,goal_id,created_by_user_id,title) VALUES('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','Submeta');
INSERT INTO public.project(id,owner_user_id,created_by_user_id,name,status) VALUES('019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Proyecto','active');
INSERT INTO public.project_milestone(id,owner_user_id,project_id,title) VALUES('019a0000-0000-7000-8000-000000000014','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000013','Hito');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES('019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Tarea','todo','UTC');

UPDATE public.task SET due_date=CURRENT_DATE WHERE id='019a0000-0000-7000-8000-000000000015';
UPDATE public.task SET due_date=CURRENT_DATE+1 WHERE id='019a0000-0000-7000-8000-000000000015';
UPDATE public.task SET due_date=CURRENT_DATE WHERE id='019a0000-0000-7000-8000-000000000015';
UPDATE public.task SET due_date=NULL WHERE id='019a0000-0000-7000-8000-000000000015';
DO $t$ BEGIN IF (SELECT count(*) FROM public.task_deferral_event)<>1 THEN RAISE EXCEPTION 'Postponement not distinguished from date removal or earlier due date';END IF;END $t$;
INSERT INTO public.life_pressure_preference(id,owner_user_id) VALUES('019a0000-0000-7000-8000-000000000401','019a0000-0000-7000-8000-000000000001');
DO $t$ BEGIN IF (SELECT enabled FROM public.life_pressure_preference) THEN RAISE EXCEPTION 'Discipline not opt-in';END IF;END $t$;
UPDATE public.life_pressure_preference SET enabled=true WHERE id='019a0000-0000-7000-8000-000000000401';
UPDATE public.life_pressure_preference SET enabled=false,pause_until=now()+interval '1 day' WHERE id='019a0000-0000-7000-8000-000000000401';
DO $t$ BEGIN IF (SELECT enabled FROM public.life_pressure_preference) OR (SELECT revision FROM public.life_pressure_preference)<>3 THEN RAISE EXCEPTION 'Emergency disable not recorded';END IF;END $t$;
INSERT INTO public.weekly_life_review(id,owner_user_id,week_start,revision,achievements,obstacles,next_priorities,recovery_plan) VALUES
('019a0000-0000-7000-8000-000000000402','019a0000-0000-7000-8000-000000000001',date_trunc('week',CURRENT_DATE)::date,1,'Resultado','Tiempo','Prioridad','Descanso'),
('019a0000-0000-7000-8000-000000000403','019a0000-0000-7000-8000-000000000001',date_trunc('week',CURRENT_DATE)::date,2,'Resultado revisado','Tiempo','Prioridad','Descanso');
INSERT INTO public.life_pressure_checkin(id,owner_user_id,observed_level,cause,explanation,recovery_plan,decision) VALUES('019a0000-0000-7000-8000-000000000404','019a0000-0000-7000-8000-000000000001','warning','rest','Necesito descanso','Revisar prioridades','correct');
DO $t$ BEGIN IF (SELECT count(*) FROM public.weekly_life_review)<>2 OR (SELECT count(*) FROM public.life_pressure_checkin)<>1 OR (SELECT area_count FROM public.task_area_attribution)<>0 THEN RAISE EXCEPTION 'Review, check-in or attribution incorrect';END IF;END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN IF EXISTS(SELECT 1 FROM public.weekly_life_review) OR EXISTS(SELECT 1 FROM public.life_pressure_preference) OR EXISTS(SELECT 1 FROM public.life_pressure_checkin) OR EXISTS(SELECT 1 FROM public.task_deferral_event) OR EXISTS(SELECT 1 FROM public.task_area_attribution) THEN RAISE EXCEPTION 'Private statistics leaked';END IF;END $t$;
RESET ROLE;
DO $t$ BEGIN IF has_table_privilege('anon','public.weekly_life_review','SELECT') OR has_any_column_privilege('authenticated','public.task_deferral_event','INSERT') OR has_any_column_privilege('authenticated','public.weekly_life_review','UPDATE') THEN RAISE EXCEPTION 'Unsafe grants';END IF;END $t$;
ROLLBACK;