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
DO $t$ BEGIN IF (SELECT count(*) FROM public.progress_node_detail)<>5 THEN RAISE EXCEPTION 'Missing shared identities';END IF;END $t$;
INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES
('019a0000-0000-7000-8000-000000000101','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000013','confirmed','Proyecto necesario'),
('019a0000-0000-7000-8000-000000000102','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000013','019a0000-0000-7000-8000-000000000015','suggested','Tarea necesaria');
DO $t$ BEGIN
 BEGIN
 INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000103','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000011','confirmed','Ciclo');
 RAISE EXCEPTION 'Cycle accepted'; EXCEPTION WHEN check_violation THEN NULL;END;
 BEGIN
 INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000104','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000013','confirmed','Duplicado');
 RAISE EXCEPTION 'Duplicate accepted'; EXCEPTION WHEN unique_violation THEN NULL;END;
END $t$;
INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000109','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000015','019a0000-0000-7000-8000-000000000012','confirmed','Submeta previa');
DO $t$ BEGIN
 BEGIN UPDATE public.task SET status='in_progress' WHERE id='019a0000-0000-7000-8000-000000000015'; RAISE EXCEPTION 'Blocked task started'; EXCEPTION WHEN check_violation THEN NULL;END;
 IF (SELECT parent_id FROM public.progress_node_detail WHERE entity_type='milestone') IS DISTINCT FROM '019a0000-0000-7000-8000-000000000013'::uuid THEN RAISE EXCEPTION 'Milestone navigation missing'; END IF;
END $t$;
UPDATE public.subgoal SET status='completed' WHERE id='019a0000-0000-7000-8000-000000000012';
UPDATE public.task SET status='in_progress' WHERE id='019a0000-0000-7000-8000-000000000015';
DO $t$ BEGIN IF NOT EXISTS(SELECT 1 FROM public.task WHERE id='019a0000-0000-7000-8000-000000000015' AND status='in_progress') THEN RAISE EXCEPTION 'Satisfied task did not start'; END IF;END $t$;
UPDATE public.progress_dependency SET status='confirmed' WHERE id='019a0000-0000-7000-8000-000000000102';
UPDATE public.progress_dependency SET status='withdrawn' WHERE id='019a0000-0000-7000-8000-000000000101';
DO $t$ BEGIN
 IF (SELECT count(*) FROM public.progress_dependency_history)<>5 OR (SELECT count(*) FROM public.progress_node)<>5 THEN RAISE EXCEPTION 'History or identity lost';END IF;
END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.progress_node_detail) OR EXISTS(SELECT 1 FROM public.progress_dependency) OR EXISTS(SELECT 1 FROM public.progress_dependency_history) THEN RAISE EXCEPTION 'Cross-owner read';END IF;
 BEGIN
 INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000105','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000013','confirmed','Other');
 RAISE EXCEPTION 'Cross-owner edge accepted'; EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN NULL;END;
END $t$;
RESET ROLE;
DO $t$ BEGIN
 IF has_table_privilege('anon','public.progress_node_detail','SELECT') OR has_any_column_privilege('authenticated','public.progress_node','INSERT') OR has_any_column_privilege('authenticated','public.progress_dependency_history','INSERT') THEN RAISE EXCEPTION 'Unsafe grants';END IF;
END $t$;
ROLLBACK;
