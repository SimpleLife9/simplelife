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

INSERT INTO public.success_criterion(id,owner_user_id,title,goal_id,description,comparison,target_value,unit) VALUES('019a0000-0000-7000-8000-000000000301','019a0000-0000-7000-8000-000000000001','Capital','019a0000-0000-7000-8000-000000000011','Capital mínimo','gte',100,'USD');
INSERT INTO public.evidence(id,owner_user_id,title,kind,source,description,occurred_on,provenance,numeric_value,unit) VALUES('019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000001','Saldo','observation','Registro manual','Valor verificado por usuario',CURRENT_DATE,'verified',120,'USD');
INSERT INTO public.evidence_relation(id,owner_user_id,evidence_id,goal_id,status) VALUES('019a0000-0000-7000-8000-000000000303','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000011','confirmed');
INSERT INTO public.evidence_relation(id,owner_user_id,evidence_id,success_criterion_id,status) VALUES('019a0000-0000-7000-8000-000000000304','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000301','suggested');
DO $t$ BEGIN
 IF (SELECT criterion_state FROM public.success_criterion_state)<>'unproven' THEN RAISE EXCEPTION 'Suggestion or direct evidence credited'; END IF;
 BEGIN INSERT INTO public.evidence_relation(id,owner_user_id,evidence_id,goal_id,success_criterion_id,status) VALUES('019a0000-0000-7000-8000-000000000305','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000301','confirmed');RAISE EXCEPTION 'Multiple targets accepted';EXCEPTION WHEN check_violation THEN NULL;END;
END $t$;
UPDATE public.evidence_relation SET status='confirmed' WHERE id='019a0000-0000-7000-8000-000000000304';
DO $t$ BEGIN
 IF (SELECT criterion_state FROM public.success_criterion_state)<>'satisfied' OR (SELECT verified_count FROM public.success_criterion_state)<>1 OR (SELECT count(*) FROM public.evidence)<>1 THEN RAISE EXCEPTION 'Evidence count or criterion incorrect';END IF;
 BEGIN INSERT INTO public.evidence_relation(id,owner_user_id,evidence_id,success_criterion_id,status) VALUES('019a0000-0000-7000-8000-000000000306','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000301','confirmed');RAISE EXCEPTION 'Duplicate accepted';EXCEPTION WHEN unique_violation THEN NULL;END;
 IF EXISTS(SELECT 1 FROM public.goal WHERE status='completed') THEN RAISE EXCEPTION 'Goal auto-completed';END IF;
END $t$;
INSERT INTO public.indicator_definition(id,owner_user_id,title,unit,method,periodicity) VALUES('019a0000-0000-7000-8000-000000000310','019a0000-0000-7000-8000-000000000001','Ventas','CUP','Total declarado','daily');
INSERT INTO public.indicator_observation(id,owner_user_id,indicator_definition_id,value,unit,period_start,period_end,observed_on,source,provenance,revision) VALUES
('019a0000-0000-7000-8000-000000000311','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000310',100,'CUP',CURRENT_DATE,CURRENT_DATE,CURRENT_DATE,'Fuente','recorded',1),
('019a0000-0000-7000-8000-000000000312','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000310',110,'CUP',CURRENT_DATE,CURRENT_DATE,CURRENT_DATE,'Corrección','verified',2);
DO $t$ BEGIN IF (SELECT count(*) FROM public.indicator_observation)<>2 THEN RAISE EXCEPTION 'Historical record missing';END IF;END $t$;
UPDATE public.evidence_relation SET status='withdrawn' WHERE id='019a0000-0000-7000-8000-000000000304';
DO $t$ BEGIN IF (SELECT criterion_state FROM public.success_criterion_state)<>'unproven' OR (SELECT count(*) FROM public.evidence)<>1 THEN RAISE EXCEPTION 'Withdrawal failed';END IF;END $t$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $t$ BEGIN
 IF EXISTS(SELECT 1 FROM public.evidence) OR EXISTS(SELECT 1 FROM public.evidence_relation) OR EXISTS(SELECT 1 FROM public.success_criterion_state) OR EXISTS(SELECT 1 FROM public.indicator_observation) THEN RAISE EXCEPTION 'Cross owner read';END IF;
 BEGIN INSERT INTO public.evidence_relation(id,owner_user_id,evidence_id,goal_id,status) VALUES('019a0000-0000-7000-8000-000000000307','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000302','019a0000-0000-7000-8000-000000000011','confirmed');RAISE EXCEPTION 'Cross owner relation accepted';EXCEPTION WHEN foreign_key_violation OR insufficient_privilege THEN NULL;END;
END $t$;
RESET ROLE;
DO $t$ BEGIN IF has_table_privilege('anon','public.evidence','SELECT') OR has_any_column_privilege('authenticated','public.indicator_observation','UPDATE') OR has_table_privilege('authenticated','public.evidence_relation','DELETE') THEN RAISE EXCEPTION 'Unsafe grants';END IF;END $t$;
ROLLBACK;