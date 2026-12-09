BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','00000000-0000-0000-0000-000000000000','authenticated','authenticated','planner-exec-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','00000000-0000-0000-0000-000000000000','authenticated','authenticated','planner-exec-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000001','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Planner A'),
('019a0000-0000-7000-8000-000000000002','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','Planner B');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES
('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-000000000001','019a0000-0000-7000-8000-000000000001','Planner task A','todo','America/Havana'),
('019a0000-0000-7000-8000-000000000012','019a0000-0000-7000-8000-000000000002','019a0000-0000-7000-8000-000000000002','Planner task B','todo','America/Havana');
DO $$ BEGIN
 IF has_function_privilege('anon','public.record_planner_execution(uuid,uuid,timestamptz,text,text)','EXECUTE') OR has_function_privilege('service_role','public.record_planner_execution(uuid,uuid,timestamptz,text,text)','EXECUTE') OR has_any_column_privilege('authenticated','public.planner_execution_event','INSERT') OR has_any_column_privilege('authenticated','public.planner_execution_event','UPDATE') OR has_table_privilege('authenticated','public.planner_execution_event','DELETE') THEN RAISE EXCEPTION 'Unsafe journal grants'; END IF;
END $$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
DO $$ DECLARE v_task uuid:='019a0000-0000-7000-8000-000000000011';v_start uuid:='019a0000-0000-7000-8000-000000000101';v_version timestamptz; BEGIN
 SELECT updated_at INTO v_version FROM public.task WHERE id=v_task;
 PERFORM public.record_planner_execution(v_start,v_task,v_version,'start',NULL);
 PERFORM public.record_planner_execution(v_start,v_task,v_version,'start',NULL);
 IF (SELECT count(*) FROM public.planner_execution_event)<>1 THEN RAISE EXCEPTION 'Duplicate receipt'; END IF;
 BEGIN
 PERFORM public.record_planner_execution(v_start,v_task,v_version,'start','different');
 RAISE EXCEPTION 'Changed replay accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN
 PERFORM public.record_planner_execution('019a0000-0000-7000-8000-000000000102',v_task,v_version-interval '1 second','partial','stale');
 RAISE EXCEPTION 'Stale transition accepted';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
 BEGIN
 PERFORM public.record_planner_execution('019a0000-0000-7000-8000-000000000103','019a0000-0000-7000-8000-000000000012',v_version,'start',NULL);
 RAISE EXCEPTION 'Cross-owner write accepted';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 SELECT updated_at INTO v_version FROM public.task WHERE id=v_task;
 PERFORM public.record_planner_execution('019a0000-0000-7000-8000-000000000104',v_task,v_version,'partial','Progress preserved');
 IF (SELECT status FROM public.task WHERE id=v_task)<>'todo' OR (SELECT completion_outcome FROM public.task WHERE id=v_task)<>'partial_progress' THEN RAISE EXCEPTION 'Incorrect partial result'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.planner_execution_event WHERE action='partial' AND note='Progress preserved') THEN RAISE EXCEPTION 'Missing journal evidence'; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $$ BEGIN IF EXISTS(SELECT 1 FROM public.planner_execution_event) THEN RAISE EXCEPTION 'Cross-owner journal read'; END IF; END $$;
RESET ROLE;
ROLLBACK;
