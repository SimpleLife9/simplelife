BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0093','00000000-0000-0000-0000-000000000000','authenticated','authenticated','aria-bridge-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb94','00000000-0000-0000-0000-000000000000','authenticated','authenticated','aria-bridge-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000093','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0093','Bridge A'),
('019a0000-0000-7000-8000-000000000094','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb94','Bridge B');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status) VALUES
('019a0000-0000-7000-8000-000000000095','019a0000-0000-7000-8000-000000000093','019a0000-0000-7000-8000-000000000093','Private fixture','blocked');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0093"}',true);
DO $disabled$ BEGIN
  BEGIN PERFORM public.aria_dev_issue_context_ticket('tasks');
    RAISE EXCEPTION 'DEV context enabled by default';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $disabled$;
RESET ROLE;
UPDATE private.aria_dev_context_config SET enabled=true WHERE id;
SET LOCAL ROLE authenticated;
DO $qa_denied$ BEGIN
 BEGIN PERFORM public.aria_dev_issue_context_ticket('tasks'); RAISE EXCEPTION 'non QA profile allowed';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $qa_denied$;
RESET ROLE;
INSERT INTO private.aria_dev_qa_profile(owner_user_id) VALUES('019a0000-0000-7000-8000-000000000093'),('019a0000-0000-7000-8000-000000000094');
SET LOCAL ROLE authenticated;
DO $issue$ BEGIN
  PERFORM set_config('test.ticket',public.aria_dev_issue_context_ticket('tasks'),true);
  PERFORM set_config('test.revoked',public.aria_dev_issue_context_ticket('goals'),true);
  IF current_setting('test.ticket') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'invalid token'; END IF;
  IF has_function_privilege('authenticated','public.aria_dev_redeem_context_ticket(text)','execute')
     OR has_function_privilege('anon','public.aria_dev_issue_context_ticket(text)','execute')
     OR has_function_privilege('anon','public.aria_dev_revoke_context_tickets()','execute')
     OR has_schema_privilege('authenticated','private','usage')
     THEN RAISE EXCEPTION 'unexpected privileges'; END IF;
  BEGIN PERFORM public.aria_dev_issue_context_ticket('all'); RAISE EXCEPTION 'unknown scope allowed';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
  PERFORM set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb94"}',true);
  IF public.aria_dev_revoke_context_tickets()<>0 THEN RAISE EXCEPTION 'cross-owner revocation'; END IF;
  PERFORM set_config('test.peer',public.aria_dev_issue_context_ticket('tasks'),true);
END $issue$;
RESET ROLE;
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
DO $redeem$ BEGIN
  IF public.aria_dev_redeem_context_ticket(current_setting('test.ticket'))<> '{"scope":"tasks","count":1,"truncated":false}'::jsonb THEN RAISE EXCEPTION 'owner result'; END IF;
  IF public.aria_dev_redeem_context_ticket(current_setting('test.peer'))<> '{"scope":"tasks","count":0,"truncated":false}'::jsonb THEN RAISE EXCEPTION 'peer result'; END IF;
  BEGIN PERFORM public.aria_dev_redeem_context_ticket(current_setting('test.ticket')); RAISE EXCEPTION 'replay accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN PERFORM public.aria_dev_redeem_context_ticket(repeat('0',64)); RAISE EXCEPTION 'forged ticket accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $redeem$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0093"}',true);
DO $revoke$ BEGIN
  IF public.aria_dev_revoke_context_tickets()<>1 THEN RAISE EXCEPTION 'owner revoke failed'; END IF;
  PERFORM set_config('test.expired',public.aria_dev_issue_context_ticket('habits'),true);
END $revoke$;
RESET ROLE;
UPDATE private.aria_dev_context_ticket SET issued_at=clock_timestamp()-interval '3 minutes',expires_at=clock_timestamp()-interval '2 minutes'
 WHERE ticket_hash=extensions.digest(current_setting('test.expired'),'sha256');
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
DO $invalid$ BEGIN
  BEGIN PERFORM public.aria_dev_redeem_context_ticket(current_setting('test.revoked')); RAISE EXCEPTION 'revoked accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN PERFORM public.aria_dev_redeem_context_ticket(current_setting('test.expired')); RAISE EXCEPTION 'expired accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $invalid$;
RESET ROLE;
DO $cap$ BEGIN
 IF (SELECT used FROM private.aria_dev_redemption_budget WHERE day_utc=(clock_timestamp() AT TIME ZONE 'UTC')::date)<>2 THEN RAISE EXCEPTION 'bad consumption count'; END IF;
 UPDATE private.aria_dev_redemption_budget SET used=5 WHERE day_utc=(clock_timestamp() AT TIME ZONE 'UTC')::date;
END $cap$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0093"}',true);
SELECT set_config('test.overbudget',public.aria_dev_issue_context_ticket('tasks'),true);
RESET ROLE;
SET LOCAL ROLE anon;
DO $limit$ BEGIN
 BEGIN PERFORM public.aria_dev_redeem_context_ticket(current_setting('test.overbudget')); RAISE EXCEPTION 'daily limit failed';
 EXCEPTION WHEN program_limit_exceeded THEN NULL; END;
END $limit$;
RESET ROLE;
ROLLBACK;
