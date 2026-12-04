-- Core domain RLS regression test. Run only against ephemeral CI Postgres or
-- hosted DEV inside this transaction; every synthetic row is rolled back.
BEGIN;

INSERT INTO auth.users (id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data)
VALUES
 ('c1c1c1c1-1111-4111-8111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','phase1-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}'::jsonb,'{}'::jsonb),
 ('d2d2d2d2-2222-4222-8222-222222222222','00000000-0000-0000-0000-000000000000','authenticated','authenticated','phase1-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}'::jsonb,'{}'::jsonb);
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
 ('019b9a00-0000-7000-8000-000000000001','c1c1c1c1-1111-4111-8111-111111111111','Phase1 QA A'),
 ('019b9a00-0000-7000-8000-000000000002','d2d2d2d2-2222-4222-8222-222222222222','Phase1 QA B');
INSERT INTO public.life_area(id,owner_user_id,created_by_user_id,title) VALUES
 ('019b9a00-0000-7000-8000-000000000011','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','A area'),
 ('019b9a00-0000-7000-8000-000000000012','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','B area');
INSERT INTO public.goal(id,owner_user_id,created_by_user_id,life_area_id,title) VALUES
 ('019b9a00-0000-7000-8000-000000000021','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000011','A goal'),
 ('019b9a00-0000-7000-8000-000000000022','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000012','B goal');
INSERT INTO public.subgoal(id,goal_id,created_by_user_id,title) VALUES
 ('019b9a00-0000-7000-8000-000000000031','019b9a00-0000-7000-8000-000000000021','019b9a00-0000-7000-8000-000000000001','A subgoal'),
 ('019b9a00-0000-7000-8000-000000000032','019b9a00-0000-7000-8000-000000000022','019b9a00-0000-7000-8000-000000000002','B subgoal');
INSERT INTO public.project(id,owner_user_id,created_by_user_id,name) VALUES
 ('019b9a00-0000-7000-8000-000000000041','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','A project'),
 ('019b9a00-0000-7000-8000-000000000042','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','B project');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action) VALUES
 ('019b9a00-0000-7000-8000-000000000051','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','A task'),
 ('019b9a00-0000-7000-8000-000000000052','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','B task');
INSERT INTO public.note_idea(id,owner_user_id,created_by_user_id,kind,title,content) VALUES
 ('019b9a00-0000-7000-8000-000000000061','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','note','A note','A content'),
 ('019b9a00-0000-7000-8000-000000000062','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','note','B note','B content');
INSERT INTO public.user_list(id,owner_user_id,created_by_user_id,name) VALUES
 ('019b9a00-0000-7000-8000-000000000071','019b9a00-0000-7000-8000-000000000001','019b9a00-0000-7000-8000-000000000001','A list'),
 ('019b9a00-0000-7000-8000-000000000072','019b9a00-0000-7000-8000-000000000002','019b9a00-0000-7000-8000-000000000002','B list');
INSERT INTO public.list_item(id,list_id,content) VALUES
 ('019b9a00-0000-7000-8000-000000000081','019b9a00-0000-7000-8000-000000000071','A item'),
 ('019b9a00-0000-7000-8000-000000000082','019b9a00-0000-7000-8000-000000000072','B item');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'c1c1c1c1-1111-4111-8111-111111111111';
DO $test$
DECLARE n bigint; affected bigint; denied boolean := false;
BEGIN
 SELECT count(*) INTO n FROM public.life_area WHERE id IN ('019b9a00-0000-7000-8000-000000000011','019b9a00-0000-7000-8000-000000000012'); IF n<>1 THEN RAISE EXCEPTION 'A life_area isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.goal WHERE id IN ('019b9a00-0000-7000-8000-000000000021','019b9a00-0000-7000-8000-000000000022'); IF n<>1 THEN RAISE EXCEPTION 'A goal isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.subgoal WHERE id IN ('019b9a00-0000-7000-8000-000000000031','019b9a00-0000-7000-8000-000000000032'); IF n<>1 THEN RAISE EXCEPTION 'A subgoal isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.project WHERE id IN ('019b9a00-0000-7000-8000-000000000041','019b9a00-0000-7000-8000-000000000042'); IF n<>1 THEN RAISE EXCEPTION 'A project isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.task WHERE id IN ('019b9a00-0000-7000-8000-000000000051','019b9a00-0000-7000-8000-000000000052'); IF n<>1 THEN RAISE EXCEPTION 'A task isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.note_idea WHERE id IN ('019b9a00-0000-7000-8000-000000000061','019b9a00-0000-7000-8000-000000000062'); IF n<>1 THEN RAISE EXCEPTION 'A note isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.user_list WHERE id IN ('019b9a00-0000-7000-8000-000000000071','019b9a00-0000-7000-8000-000000000072'); IF n<>1 THEN RAISE EXCEPTION 'A list isolation failed'; END IF;
 SELECT count(*) INTO n FROM public.list_item WHERE id IN ('019b9a00-0000-7000-8000-000000000081','019b9a00-0000-7000-8000-000000000082'); IF n<>1 THEN RAISE EXCEPTION 'A list-item isolation failed'; END IF;
 UPDATE public.life_area SET title='A area edited' WHERE id='019b9a00-0000-7000-8000-000000000011'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own life_area update failed'; END IF;
 UPDATE public.goal SET title='A goal edited' WHERE id='019b9a00-0000-7000-8000-000000000021'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own goal update failed'; END IF;
 UPDATE public.subgoal SET title='A subgoal edited' WHERE id='019b9a00-0000-7000-8000-000000000031'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own subgoal update failed'; END IF;
 UPDATE public.project SET name='A project edited' WHERE id='019b9a00-0000-7000-8000-000000000041'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own project update failed'; END IF;
 UPDATE public.task SET action='A task edited' WHERE id='019b9a00-0000-7000-8000-000000000051'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own task update failed'; END IF;
 UPDATE public.note_idea SET content='A content edited' WHERE id='019b9a00-0000-7000-8000-000000000061'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own note update failed'; END IF;
 UPDATE public.user_list SET name='A list edited' WHERE id='019b9a00-0000-7000-8000-000000000071'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own list update failed'; END IF;
 UPDATE public.list_item SET is_checked=true WHERE id='019b9a00-0000-7000-8000-000000000081'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'Own list-item update failed'; END IF;
 UPDATE public.task SET action='forged' WHERE id='019b9a00-0000-7000-8000-000000000052'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>0 THEN RAISE EXCEPTION 'A updated B task'; END IF;
 UPDATE public.goal SET title='forged' WHERE id='019b9a00-0000-7000-8000-000000000022'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>0 THEN RAISE EXCEPTION 'A updated B goal'; END IF;
 UPDATE public.project SET name='forged' WHERE id='019b9a00-0000-7000-8000-000000000042'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>0 THEN RAISE EXCEPTION 'A updated B project'; END IF;
 BEGIN UPDATE public.task SET owner_user_id='019b9a00-0000-7000-8000-000000000002' WHERE id='019b9a00-0000-7000-8000-000000000051'; EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Owner column update was not blocked'; END IF;
 denied:=false;
 BEGIN DELETE FROM public.task WHERE id='019b9a00-0000-7000-8000-000000000051'; EXCEPTION WHEN insufficient_privilege THEN denied:=true; END;
 IF NOT denied THEN RAISE EXCEPTION 'Physical task delete was not blocked'; END IF;
END;
$test$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = 'd2d2d2d2-2222-4222-8222-222222222222';
DO $test$
DECLARE n bigint; affected bigint;
BEGIN
 SELECT count(*) INTO n FROM public.task WHERE id IN ('019b9a00-0000-7000-8000-000000000051','019b9a00-0000-7000-8000-000000000052'); IF n<>1 THEN RAISE EXCEPTION 'B task isolation failed'; END IF;
 UPDATE public.task SET action='B task edited' WHERE id='019b9a00-0000-7000-8000-000000000052'; GET DIAGNOSTICS affected=ROW_COUNT; IF affected<>1 THEN RAISE EXCEPTION 'B own task update failed'; END IF;
END;
$test$;
RESET ROLE;
ROLLBACK;
