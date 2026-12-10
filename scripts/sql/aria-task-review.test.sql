BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091','00000000-0000-0000-0000-000000000000','authenticated','authenticated','focus-owner@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92','00000000-0000-0000-0000-000000000000','authenticated','authenticated','focus-peer@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
 ('019a0000-0000-7000-8000-000000000091','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091','Focus owner'),
 ('019a0000-0000-7000-8000-000000000092','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92','Focus peer');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091"}',true);
DO $test$
DECLARE
  owner_id uuid := '019a0000-0000-7000-8000-000000000091';
  peer_id uuid := '019a0000-0000-7000-8000-000000000092';
  request uuid := '019a0000-0000-7000-8000-0000000000aa';
BEGIN
  BEGIN
    PERFORM public.aria_review_blocked_tasks(owner_id,request);
    RAISE EXCEPTION 'default permission unexpectedly enabled';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  PERFORM public.aria_set_task_review(owner_id,true);
  IF public.aria_review_blocked_tasks(owner_id,request) <> 0 THEN RAISE EXCEPTION 'unexpected initial count'; END IF;
  INSERT INTO public.task(id, owner_user_id, created_by_user_id, action, status)
    VALUES(request,owner_id,owner_id,'Review fixture','blocked');
  IF public.aria_review_blocked_tasks(owner_id,request) <> 0 OR
     public.aria_review_blocked_tasks(owner_id,'019a0000-0000-7000-8000-0000000000ab') <> 1
  THEN RAISE EXCEPTION 'receipt replay or task filter failed'; END IF;
  PERFORM public.aria_approve_review_reminder(owner_id,'019a0000-0000-7000-8000-0000000000ab',now()+interval '1 day');
  PERFORM public.aria_approve_review_reminder(owner_id,'019a0000-0000-7000-8000-0000000000ab',now()+interval '1 day');
  IF (SELECT count(*) FROM public.focus_reminder WHERE owner_user_id=owner_id)<>1 THEN RAISE EXCEPTION 'approval count'; END IF;
  BEGIN
    PERFORM public.aria_approve_review_reminder(owner_id,'019a0000-0000-7000-8000-0000000000ab',now()+interval '2 days');
    RAISE EXCEPTION 'replayed different approval accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
  PERFORM public.aria_daily_task_review(owner_id,'019a0000-0000-7000-8000-0000000000ac');
  IF EXISTS(SELECT 1 FROM public.aria_task_review_receipt WHERE review_day IS NOT NULL)
  THEN RAISE EXCEPTION 'daily review ran without permission'; END IF;
  UPDATE public.aria_task_review_permission SET daily_review=true WHERE owner_user_id=owner_id;
  PERFORM public.aria_daily_task_review(owner_id,'019a0000-0000-7000-8000-0000000000ac');
  PERFORM public.aria_daily_task_review(owner_id,'019a0000-0000-7000-8000-0000000000ad');
  IF (SELECT count(*) FROM public.aria_task_review_receipt WHERE review_day IS NOT NULL AND blocked_count=1)<>1
  THEN RAISE EXCEPTION 'daily receipt not unique'; END IF;
  PERFORM public.aria_set_task_review(owner_id,false);
  IF EXISTS(SELECT 1 FROM public.aria_task_review_permission WHERE daily_review)
  THEN RAISE EXCEPTION 'daily review survived revocation'; END IF;
  BEGIN
    PERFORM public.aria_review_blocked_tasks(owner_id,request);
    RAISE EXCEPTION 'revoked permission allowed replay';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  PERFORM set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92"}',true);
  PERFORM public.aria_set_task_review(peer_id,true);
  IF public.aria_review_blocked_tasks(peer_id,request) <> 0 OR
     EXISTS(SELECT 1 FROM public.aria_task_review_receipt WHERE owner_user_id=owner_id)
  THEN RAISE EXCEPTION 'cross-owner data visible'; END IF;
  BEGIN
    PERFORM public.aria_set_task_review(owner_id,true);
    RAISE EXCEPTION 'cross-owner grant allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM public.aria_review_blocked_tasks(owner_id,request);
    RAISE EXCEPTION 'cross-owner review allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  IF has_function_privilege('anon','public.aria_review_blocked_tasks(uuid,uuid)','execute')
    OR has_table_privilege('authenticated','public.aria_task_review_receipt','insert')
  THEN RAISE EXCEPTION 'unexpected audit privileges'; END IF;
END
$test$;
ROLLBACK;
