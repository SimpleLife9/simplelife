BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091','00000000-0000-0000-0000-000000000000','authenticated','authenticated','focus-owner@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92','00000000-0000-0000-0000-000000000000','authenticated','authenticated','focus-peer@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
 ('019a0000-0000-7000-8000-000000000091','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091','Focus owner'),
 ('019a0000-0000-7000-8000-000000000092','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92','Focus peer');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0091"}',true);
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action) VALUES
 ('019a0000-0000-7000-8000-000000000090','019a0000-0000-7000-8000-000000000091','019a0000-0000-7000-8000-000000000091','Focus test task');
INSERT INTO public.focus_session(id,owner_user_id,mode,started_at,ended_at,elapsed_ms,outcome,task_id) VALUES
 ('019a0000-0000-7000-8000-000000000093','019a0000-0000-7000-8000-000000000091','focus',now()-interval '30 minutes',now(),1500000,'completed','019a0000-0000-7000-8000-000000000090');
INSERT INTO public.focus_session(id,owner_user_id,mode,started_at,ended_at,elapsed_ms,outcome) VALUES
 ('019a0000-0000-7000-8000-000000000093','019a0000-0000-7000-8000-000000000091','focus',now()-interval '30 minutes',now(),1500000,'completed') ON CONFLICT(id) DO NOTHING;
INSERT INTO public.focus_reminder(id,owner_user_id,title,kind,local_start,time_zone,recurrence) VALUES
 ('019a0000-0000-7000-8000-000000000094','019a0000-0000-7000-8000-000000000091','One-time alarm','alarm',(now() AT TIME ZONE 'America/Puerto_Rico')-interval '1 hour','America/Puerto_Rico','once'),
 ('019a0000-0000-7000-8000-000000000095','019a0000-0000-7000-8000-000000000091','Daily reminder','reminder',(now() AT TIME ZONE 'America/Puerto_Rico')-interval '3 days 1 hour','America/Puerto_Rico','daily'),
 ('019a0000-0000-7000-8000-000000000096','019a0000-0000-7000-8000-000000000091','Future','reminder',(now() AT TIME ZONE 'America/Puerto_Rico')+interval '1 day','America/Puerto_Rico','once'),
 ('019a0000-0000-7000-8000-000000000097','019a0000-0000-7000-8000-000000000091','Weekly','reminder',date_trunc('day',now() AT TIME ZONE 'America/Puerto_Rico')-interval '7 days','America/Puerto_Rico','weekly');
INSERT INTO public.focus_preference(owner_user_id,focus_minutes,break_minutes,show_in_app) VALUES ('019a0000-0000-7000-8000-000000000091',40,10,true);
INSERT INTO public.focus_reminder(id,owner_user_id,title,kind,local_start,time_zone,recurrence) VALUES
 ('019a0000-0000-7000-8000-0000000000a1','019a0000-0000-7000-8000-000000000091','Spring gap','reminder','2024-03-10 02:30','America/New_York','once'),
 ('019a0000-0000-7000-8000-0000000000a2','019a0000-0000-7000-8000-000000000091','Autumn fold','reminder','2024-11-03 01:30','America/New_York','once');
DO $test$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE title='Spring gap' AND occurrence_at='2024-03-10 07:30Z'::timestamptz)
 OR NOT EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE title='Autumn fold' AND occurrence_at='2024-11-03 06:30Z'::timestamptz)
 THEN RAISE EXCEPTION 'DST occurrence resolution changed'; END IF;
 IF (SELECT count(*) FROM public.focus_session)<>1 THEN RAISE EXCEPTION 'session retry duplicated'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.focus_session WHERE task_id='019a0000-0000-7000-8000-000000000090') THEN RAISE EXCEPTION 'task link missing'; END IF;
 IF (SELECT count(*) FROM public.focus_due_occurrence WHERE title='One-time alarm')<>1 OR
 (SELECT count(*) FROM public.focus_due_occurrence WHERE title='Daily reminder')<3 OR
 EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE title='Future') THEN RAISE EXCEPTION 'due occurrence mismatch'; END IF;
 IF (SELECT count(*) FROM public.focus_due_occurrence WHERE title='Weekly')<>1 THEN RAISE EXCEPTION 'weekly recurrence mismatch'; END IF;
 BEGIN
 INSERT INTO public.focus_reminder(id,owner_user_id,title,kind,local_start,time_zone,recurrence) VALUES ('019a0000-0000-7000-8000-000000000098','019a0000-0000-7000-8000-000000000091','bad zone','alarm',now()::timestamp,'Not/AZone','once');
 RAISE EXCEPTION 'bad zone accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
END $test$;
INSERT INTO public.focus_reminder_receipt(owner_user_id,reminder_id,occurrence_at)
 SELECT owner_user_id,reminder_id,occurrence_at FROM public.focus_due_occurrence WHERE title='One-time alarm' ON CONFLICT DO NOTHING;
INSERT INTO public.focus_reminder_receipt(owner_user_id,reminder_id,occurrence_at)
 SELECT owner_user_id,reminder_id,occurrence_at FROM public.focus_due_occurrence WHERE title='One-time alarm' ON CONFLICT DO NOTHING;
DO $test$ BEGIN
 IF (SELECT count(*) FROM public.focus_reminder_receipt)<>1 OR NOT EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE title='One-time alarm' AND acknowledged_at IS NOT NULL) THEN RAISE EXCEPTION 'receipt mismatch'; END IF;
 BEGIN
 INSERT INTO public.focus_reminder_receipt(owner_user_id,reminder_id,occurrence_at) VALUES ('019a0000-0000-7000-8000-000000000091','019a0000-0000-7000-8000-000000000096',now()+interval '1 day');
 RAISE EXCEPTION 'future receipt accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
END $test$;
UPDATE public.focus_reminder SET cancelled_at=now() WHERE title='Daily reminder';
DO $test$ BEGIN IF EXISTS(SELECT 1 FROM public.focus_due_occurrence WHERE title='Daily reminder') THEN RAISE EXCEPTION 'cancelled reminder visible'; END IF; END $test$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT public.reschedule_focus_reminder(
 '019a0000-0000-7000-8000-000000000096','019a0000-0000-7000-8000-0000000000a4',
 '2031-01-01 09:00','America/New_York'
);
DO $test$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.focus_reminder WHERE id='019a0000-0000-7000-8000-000000000096' AND cancelled_at IS NOT NULL)
 OR NOT EXISTS(SELECT 1 FROM public.focus_reminder WHERE id='019a0000-0000-7000-8000-0000000000a4' AND cancelled_at IS NULL AND local_start='2031-01-01 09:00')
 THEN RAISE EXCEPTION 'reschedule did not replace the reminder'; END IF;
END $test$;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb92"}',true);
DO $test$ BEGIN
 IF EXISTS(SELECT 1 FROM public.focus_session) OR EXISTS(SELECT 1 FROM public.focus_reminder) OR EXISTS(SELECT 1 FROM public.focus_due_occurrence) OR EXISTS(SELECT 1 FROM public.focus_reminder_receipt) OR EXISTS(SELECT 1 FROM public.focus_preference) THEN RAISE EXCEPTION 'private focus data leaked'; END IF;
 BEGIN
 INSERT INTO public.focus_session(id,owner_user_id,mode,started_at,ended_at,elapsed_ms,outcome) VALUES ('019a0000-0000-7000-8000-000000000099','019a0000-0000-7000-8000-000000000091','focus',now(),now(),0,'stopped');
 RAISE EXCEPTION 'cross owner insert accepted';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  INSERT INTO public.focus_session(id,owner_user_id,mode,started_at,ended_at,elapsed_ms,outcome,task_id)
  VALUES ('019a0000-0000-7000-8000-0000000000a3','019a0000-0000-7000-8000-000000000092','focus',now()-interval '1 minute',now(),60000,'completed','019a0000-0000-7000-8000-000000000090');
  RAISE EXCEPTION 'cross owner task link accepted';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $test$;
RESET ROLE;
DO $test$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relname IN ('focus_session','focus_reminder','focus_reminder_receipt','focus_preference') AND (NOT c.relrowsecurity OR has_table_privilege('anon',c.oid,'SELECT') OR has_any_column_privilege('anon',c.oid,'INSERT'))) THEN RAISE EXCEPTION 'RLS/grant regression'; END IF;
END $test$;
ROLLBACK;
