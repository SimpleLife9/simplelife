BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098','00000000-0000-0000-0000-000000000000','authenticated','authenticated','aria-bg-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb99','00000000-0000-0000-0000-000000000000','authenticated','authenticated','aria-bg-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
 ('019a0000-0000-7000-8000-000000000098','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098','Background A'),
 ('019a0000-0000-7000-8000-000000000099','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb99','Background B');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status) VALUES
 ('019a0000-0000-7000-8000-00000000009a','019a0000-0000-7000-8000-000000000098','019a0000-0000-7000-8000-000000000098','Background fixture','blocked');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098"}',true);
DO $manual$ DECLARE owner_id uuid:='019a0000-0000-7000-8000-000000000098'; req uuid:='019a0000-0000-7000-8000-00000000009b';
BEGIN
 PERFORM public.aria_set_task_review(owner_id,true);
 IF public.aria_review_blocked_tasks(owner_id,req)<>1 THEN RAISE EXCEPTION 'manual count'; END IF;
 IF public.aria_record_review_feedback(owner_id,req,false)<>false OR public.aria_record_review_feedback(owner_id,req,false)<>false THEN RAISE EXCEPTION 'feedback replay'; END IF;
 IF (SELECT suggest_reminder FROM public.aria_task_review_permission WHERE owner_user_id=owner_id)<>false THEN RAISE EXCEPTION 'feedback not learned'; END IF;
 BEGIN PERFORM public.aria_record_review_feedback(owner_id,req,true); RAISE EXCEPTION 'conflicting replay accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN UPDATE public.aria_task_review_permission SET suggest_reminder=true WHERE owner_user_id=owner_id; RAISE EXCEPTION 'direct learning allowed';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF has_schema_privilege('authenticated','private','usage') OR has_function_privilege('anon','public.aria_record_review_feedback(uuid,uuid,boolean)','execute') THEN RAISE EXCEPTION 'unexpected privileges'; END IF;
 UPDATE public.aria_task_review_permission SET daily_review=true WHERE owner_user_id=owner_id;
END $manual$;
RESET ROLE;
DO $notopted$ BEGIN
 PERFORM private.aria_background_review_batch(50);
 IF EXISTS(SELECT 1 FROM public.aria_task_review_receipt WHERE owner_user_id='019a0000-0000-7000-8000-000000000098' AND background_run) THEN RAISE EXCEPTION 'foreground consent reused as background'; END IF;
END $notopted$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098"}',true);
UPDATE public.aria_task_review_permission SET background_review=true WHERE owner_user_id='019a0000-0000-7000-8000-000000000098';
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb99"}',true);
DO $peer$ DECLARE peer_id uuid:='019a0000-0000-7000-8000-000000000099';
BEGIN
 PERFORM public.aria_set_task_review(peer_id,true);
 BEGIN PERFORM public.aria_record_review_feedback('019a0000-0000-7000-8000-000000000098','019a0000-0000-7000-8000-00000000009b',true); RAISE EXCEPTION 'cross-owner feedback';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $peer$;
RESET ROLE;
DO $run$ BEGIN
 PERFORM private.aria_background_review_batch(50);
 PERFORM private.aria_background_review_batch(50);
 IF (SELECT count(*) FROM public.aria_task_review_receipt WHERE owner_user_id='019a0000-0000-7000-8000-000000000098' AND background_run AND blocked_count=1)<>1 THEN RAISE EXCEPTION 'background idempotency/count'; END IF;
 IF EXISTS(SELECT 1 FROM public.aria_task_review_receipt WHERE owner_user_id='019a0000-0000-7000-8000-000000000099' AND background_run) THEN RAISE EXCEPTION 'unconsented peer review'; END IF;
END $run$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098"}',true);
DO $revoke$ DECLARE owner_id uuid:='019a0000-0000-7000-8000-000000000098'; auto_req uuid;
BEGIN
 SELECT request_id INTO auto_req FROM public.aria_task_review_receipt WHERE owner_user_id=owner_id AND background_run;
 PERFORM public.aria_daily_task_review(owner_id,'019a0000-0000-7000-8000-00000000009c');
 IF (SELECT count(*) FROM public.aria_task_review_receipt WHERE owner_user_id=owner_id AND review_day IS NOT NULL)<>1 THEN RAISE EXCEPTION 'foreground/background duplicate'; END IF;
 BEGIN PERFORM public.aria_approve_review_reminder(owner_id,auto_req,now()+interval '1 day'); RAISE EXCEPTION 'agent reminder accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN PERFORM public.aria_record_review_feedback(owner_id,auto_req,true); RAISE EXCEPTION 'agent feedback accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 PERFORM public.aria_set_task_review(owner_id,false);
 IF EXISTS(SELECT 1 FROM public.aria_task_review_permission WHERE owner_user_id=owner_id AND (enabled OR daily_review OR background_review)) THEN RAISE EXCEPTION 'consent survived revocation'; END IF;
 BEGIN PERFORM public.aria_record_review_feedback(owner_id,'019a0000-0000-7000-8000-00000000009b',false); RAISE EXCEPTION 'revoked feedback replay';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $revoke$;
RESET ROLE;
ROLLBACK;
