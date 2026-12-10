BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','space-owner@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02','00000000-0000-0000-0000-000000000000','authenticated','authenticated','space-member@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
 ('cccccccc-cccc-4ccc-8ccc-cccccccccc03','00000000-0000-0000-0000-000000000000','authenticated','authenticated','space-outsider@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
 ('019a0000-0000-7000-8000-0000000000a1','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1','Space owner'),
 ('019a0000-0000-7000-8000-0000000000b2','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02','Space member'),
 ('019a0000-0000-7000-8000-0000000000c3','cccccccc-cccc-4ccc-8ccc-cccccccccc03','Space outsider');
INSERT INTO public.shared_space(id,name,kind,owner_profile_id) VALUES('019a0000-0000-7000-8000-0000000000f0','SL08 fixture','family','019a0000-0000-7000-8000-0000000000a1');
INSERT INTO public.space_member(id,space_id,profile_id,role,invited_by_profile_id) VALUES('019a0000-0000-7000-8000-0000000000f1','019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000a1','owner','019a0000-0000-7000-8000-0000000000a1');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1","email":"space-owner@example.invalid","email_verified":true}',true);
SELECT public.create_shared_space('SL08 RPC creation test','family');
DO $$ BEGIN
 IF (SELECT count(*) FROM public.shared_space WHERE name='SL08 RPC creation test')<>1 THEN RAISE EXCEPTION 'Shared-space RPC did not create a private space'; END IF;
 IF (SELECT count(*) FROM public.space_member m JOIN public.shared_space s ON s.id=m.space_id WHERE s.name='SL08 RPC creation test' AND m.role='owner' AND m.status='active')<>1 THEN RAISE EXCEPTION 'Space creator did not become its owner'; END IF;
END $$;
SELECT public.create_space_invitation('019a0000-0000-7000-8000-0000000000f0','space-member@example.invalid','member');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02","email":"space-member@example.invalid","email_verified":true}',true);
SELECT public.accept_space_invitation((SELECT id FROM public.space_invitation WHERE space_id='019a0000-0000-7000-8000-0000000000f0' AND invitee_email='space-member@example.invalid' AND status='pending'));
INSERT INTO public.space_busy_window(id,space_id,profile_id,starts_at,ends_at)
VALUES ('019a0000-0000-7000-8000-000000000011','019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000b2',now(),now()+interval '1 hour');
DO $$ BEGIN
 IF (SELECT count(*) FROM public.shared_space WHERE id='019a0000-0000-7000-8000-0000000000f0')<>1 THEN RAISE EXCEPTION 'Accepted member cannot see shared space'; END IF;
 IF (SELECT count(*) FROM public.space_member WHERE space_id='019a0000-0000-7000-8000-0000000000f0' AND status='active')<>2 THEN RAISE EXCEPTION 'Active member cannot resolve collaborator roster'; END IF;
 BEGIN
  PERFORM public.set_space_member_role('019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000b2','admin');
  RAISE EXCEPTION 'Member elevated own role';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF EXISTS(SELECT 1 FROM public.user_profile WHERE id='019a0000-0000-7000-8000-0000000000a1') THEN RAISE EXCEPTION 'Private profile leaked through membership'; END IF;
END $$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1","email":"space-owner@example.invalid","email_verified":true}',true);
INSERT INTO public.shared_list(id,space_id,title,created_by_profile_id) VALUES('019a0000-0000-7000-8000-0000000000d3','019a0000-0000-7000-8000-0000000000f0','Shared list','019a0000-0000-7000-8000-0000000000a1');
INSERT INTO public.shared_list_item(id,space_id,list_id,title,created_by_profile_id) VALUES('019a0000-0000-7000-8000-0000000000d4','019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000d3','Shared item','019a0000-0000-7000-8000-0000000000a1');
INSERT INTO public.shared_task(id,space_id,title,assignee_profile_id,created_by_profile_id) VALUES('019a0000-0000-7000-8000-0000000000d1','019a0000-0000-7000-8000-0000000000f0','Shared task','019a0000-0000-7000-8000-0000000000b2','019a0000-0000-7000-8000-0000000000a1');
INSERT INTO public.space_request(id,space_id,requester_profile_id,recipient_profile_id,title,proposed_at,time_zone)
 VALUES('019a0000-0000-7000-8000-0000000000e1','019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000a1','019a0000-0000-7000-8000-0000000000b2','Drive request','2026-12-11 20:00:00+00','America/New_York');
INSERT INTO public.space_request(id,space_id,requester_profile_id,recipient_profile_id,title,proposed_at,time_zone)
 VALUES('019a0000-0000-7000-8000-0000000000e2','019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000a1','019a0000-0000-7000-8000-0000000000b2','Second drive request','2026-12-12 20:00:00+00','America/New_York');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02","email":"space-member@example.invalid","email_verified":true}',true);
DO $$ DECLARE n integer; BEGIN
 SELECT count(*) INTO n FROM public.shared_task WHERE id='019a0000-0000-7000-8000-0000000000d1';
 IF n<>1 THEN RAISE EXCEPTION 'Active member cannot read shared task'; END IF;
 BEGIN
  INSERT INTO public.shared_task(id,space_id,title,created_by_profile_id) VALUES('019a0000-0000-7000-8000-0000000000d2','019a0000-0000-7000-8000-0000000000f0','Forbidden task','019a0000-0000-7000-8000-0000000000b2');
  RAISE EXCEPTION 'Member unexpectedly created a task';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
INSERT INTO public.space_comment(id,space_id,object_type,object_id,body,author_profile_id) VALUES('019a0000-0000-7000-8000-0000000000d5','019a0000-0000-7000-8000-0000000000f0','list','019a0000-0000-7000-8000-0000000000d3','Member comment','019a0000-0000-7000-8000-0000000000b2');
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.shared_list_item WHERE id='019a0000-0000-7000-8000-0000000000d4') OR NOT EXISTS(SELECT 1 FROM public.space_comment WHERE id='019a0000-0000-7000-8000-0000000000d5') THEN RAISE EXCEPTION 'Member collaboration not visible'; END IF;
END $$;
SELECT public.complete_shared_task('019a0000-0000-7000-8000-0000000000d1');
DO $$ BEGIN
 IF (SELECT status FROM public.shared_task WHERE id='019a0000-0000-7000-8000-0000000000d1')<>'completed' THEN RAISE EXCEPTION 'Assignee completion RPC did not update task'; END IF;
END $$;
SELECT public.respond_space_request('019a0000-0000-7000-8000-0000000000e1','accept');
SELECT public.respond_space_request('019a0000-0000-7000-8000-0000000000e1','accept');
SELECT public.respond_space_request('019a0000-0000-7000-8000-0000000000e2','counterpropose','2026-12-13 20:00:00+00','America/New_York','Alternate time');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1","email":"space-owner@example.invalid","email_verified":true}',true);
SELECT public.respond_space_request('019a0000-0000-7000-8000-0000000000e2','accept');
DO $$ BEGIN
 IF (SELECT count(*) FROM public.space_commitment WHERE request_id IN ('019a0000-0000-7000-8000-0000000000e1','019a0000-0000-7000-8000-0000000000e2'))<>2 THEN RAISE EXCEPTION 'Accepted requests did not create exactly one commitment each'; END IF;
 IF (SELECT owner_profile_id FROM public.space_commitment WHERE request_id='019a0000-0000-7000-8000-0000000000e1')<>'019a0000-0000-7000-8000-0000000000b2' THEN RAISE EXCEPTION 'Commitment owner is not the original recipient'; END IF;
 IF (SELECT starts_at FROM public.space_commitment WHERE request_id='019a0000-0000-7000-8000-0000000000e2')<>'2026-12-13 20:00:00+00'::timestamptz THEN RAISE EXCEPTION 'Accepted counterproposal time was not retained'; END IF;
END $$;
SELECT public.set_space_member_role('019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000b2','viewer');
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.space_member WHERE space_id='019a0000-0000-7000-8000-0000000000f0' AND profile_id='019a0000-0000-7000-8000-0000000000b2' AND role='viewer') THEN RAISE EXCEPTION 'Owner role change failed'; END IF;
END $$;
SELECT public.set_space_member_role('019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000b2','member');
SELECT public.set_space_object_acl('019a0000-0000-7000-8000-0000000000f0','task','019a0000-0000-7000-8000-0000000000d1','019a0000-0000-7000-8000-0000000000b2','view','deny');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02","email":"space-member@example.invalid","email_verified":true}',true);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.shared_task WHERE id='019a0000-0000-7000-8000-0000000000d1') THEN RAISE EXCEPTION 'Explicit object deny did not hide task'; END IF;
END $$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa00a1","email":"space-owner@example.invalid","email_verified":true}',true);
DO $$ BEGIN
 IF (SELECT count(*) FROM public.space_busy_window WHERE id='019a0000-0000-7000-8000-000000000011')<>1 THEN RAISE EXCEPTION 'Shared busy window not visible to active collaborator'; END IF;
END $$;
SELECT public.revoke_space_member('019a0000-0000-7000-8000-0000000000f0','019a0000-0000-7000-8000-0000000000b2');
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.space_busy_window WHERE id='019a0000-0000-7000-8000-000000000011') THEN RAISE EXCEPTION 'Revoked member availability still visible'; END IF;
END $$;

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"cccccccc-cccc-4ccc-8ccc-cccccccccc03","email":"space-outsider@example.invalid","email_verified":true}',true);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.shared_space WHERE id='019a0000-0000-7000-8000-0000000000f0') THEN RAISE EXCEPTION 'Non-member can read shared space'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_busy_window) THEN RAISE EXCEPTION 'Non-member can read availability'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_invitation WHERE invitee_email='space-member@example.invalid') THEN RAISE EXCEPTION 'Non-invitee can read invitation'; END IF;
 IF EXISTS(SELECT 1 FROM public.shared_list_item WHERE id='019a0000-0000-7000-8000-0000000000d4') OR EXISTS(SELECT 1 FROM public.space_comment WHERE id='019a0000-0000-7000-8000-0000000000d5') THEN RAISE EXCEPTION 'Non-member can read collaboration'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_object_acl WHERE space_id='019a0000-0000-7000-8000-0000000000f0') THEN RAISE EXCEPTION 'Non-member can read ACL'; END IF;
END $$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb02","email":"space-member@example.invalid","email_verified":true}',true);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.shared_space WHERE id='019a0000-0000-7000-8000-0000000000f0') THEN RAISE EXCEPTION 'Revoked member can still read shared space'; END IF;
 IF EXISTS(SELECT 1 FROM public.shared_task WHERE id='019a0000-0000-7000-8000-0000000000d1') THEN RAISE EXCEPTION 'Revoked member can still read shared task'; END IF;
 IF EXISTS(SELECT 1 FROM public.space_busy_window) THEN RAISE EXCEPTION 'Revoked member can still read availability'; END IF;
END $$;
RESET ROLE;

DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.space_busy_window WHERE id='019a0000-0000-7000-8000-000000000011') THEN RAISE EXCEPTION 'Revoked availability not physically withdrawn'; END IF;
 IF has_column_privilege('authenticated','public.shared_task','space_id','UPDATE')
 OR has_column_privilege('authenticated','public.space_request','status','INSERT')
 OR has_column_privilege('authenticated','public.shared_list_item','list_id','UPDATE')
 THEN RAISE EXCEPTION 'Identity, parent and response state must remain server controlled'; END IF;
 IF has_table_privilege('anon','public.shared_space','SELECT') OR has_table_privilege('anon','public.shared_task','INSERT') THEN RAISE EXCEPTION 'Anonymous grant found on shared-space tables'; END IF;
END $$;
ROLLBACK;
