BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','sl11-a@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12','00000000-0000-0000-0000-000000000000','authenticated','authenticated','sl11-b@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES
('019a0000-0000-7000-8000-000000000111','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','SL11 A'),
('019a0000-0000-7000-8000-000000000112','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12','SL11 B');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111"}',true);
INSERT INTO public.life_area(id,owner_user_id,created_by_user_id,title) VALUES('019a0000-0000-7000-8000-000000000116','019a0000-0000-7000-8000-000000000111','019a0000-0000-7000-8000-000000000111','SL11 area');
INSERT INTO public.goal(id,owner_user_id,created_by_user_id,life_area_id,title) VALUES('019a0000-0000-7000-8000-000000000113','019a0000-0000-7000-8000-000000000111','019a0000-0000-7000-8000-000000000111','019a0000-0000-7000-8000-000000000116','SL11 fixture');
INSERT INTO public.success_criterion(id,owner_user_id,title,goal_id,description,comparison,target_value,unit) VALUES('019a0000-0000-7000-8000-000000000114','019a0000-0000-7000-8000-000000000111','Debt','019a0000-0000-7000-8000-000000000113','Fixture','lte',0,'CUP');
INSERT INTO public.external_metric_link(id,owner_user_id,success_criterion_id,source,metric,source_scope,unit) VALUES('019a0000-0000-7000-8000-000000000115','019a0000-0000-7000-8000-000000000111','019a0000-0000-7000-8000-000000000114','cuevacoin','payable_contact_total','{"contactId":"bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb"}','CUP');
INSERT INTO public.external_metric_link(id,owner_user_id,success_criterion_id,source,metric,source_scope,unit) VALUES('019a0000-0000-7000-8000-000000000118','019a0000-0000-7000-8000-000000000111',NULL,'battlecruiser','inventory_value','{"warehouseId":"bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb"}','CUP');
DO $$ BEGIN
 IF has_function_privilege('authenticated','public.sl11_issue_metric_challenge(uuid,uuid,date,date)','EXECUTE') OR has_function_privilege('authenticated','public.sl11_redeem_verified_metric(uuid,uuid,jsonb,text)','EXECUTE') OR has_table_privilege('authenticated','public.external_metric_receipt','INSERT') OR has_function_privilege('anon','public.sl11_redeem_verified_metric(uuid,uuid,jsonb,text)','EXECUTE') THEN RAISE EXCEPTION 'unexpected public authority';END IF;
 BEGIN INSERT INTO public.external_metric_link(id,owner_user_id,success_criterion_id,source,metric,source_scope,unit) VALUES('019a0000-0000-7000-8000-000000000117','019a0000-0000-7000-8000-000000000111','019a0000-0000-7000-8000-000000000114','cuevacoin','payable_contact_total','{"contactId":"bbbbbbbb-bbbb-4bbb-bbbb-bbbbbbbbbbbb"}','USD');RAISE EXCEPTION 'unit mismatch accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $test$ DECLARE c jsonb; p jsonb; rid uuid; BEGIN
 BEGIN PERFORM public.sl11_issue_metric_challenge('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12','019a0000-0000-7000-8000-000000000118',CURRENT_DATE,CURRENT_DATE);RAISE EXCEPTION 'standalone cross-owner accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 c=public.sl11_issue_metric_challenge('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000118',CURRENT_DATE,CURRENT_DATE);
 p=c||jsonb_build_object('observedAt',c->>'issuedAt','valueMinor','1234','minorUnitScale',2,'quality','source_reported','receiptId','cccccccc-cccc-4ccc-8ccc-cccccccccccc','keyId','fixture');
 rid=public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000118',p,repeat('3',64));
 IF rid IS NULL THEN RAISE EXCEPTION 'standalone receipt missing';END IF;
 BEGIN PERFORM public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000118',p,repeat('3',64));RAISE EXCEPTION 'standalone replay accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 BEGIN PERFORM public.sl11_issue_metric_challenge('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12','019a0000-0000-7000-8000-000000000115',CURRENT_DATE,CURRENT_DATE); RAISE EXCEPTION 'cross owner issue accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 c=public.sl11_issue_metric_challenge('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',CURRENT_DATE,CURRENT_DATE);
 p=c||jsonb_build_object('observedAt',c->>'issuedAt','valueMinor','0','minorUnitScale',2,'quality','source_reported','receiptId','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','keyId','fixture');
 -- This is an explicitly synthetic service-side persistence fixture, not a signed source receipt.
 BEGIN PERFORM public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',p||jsonb_build_object('unit','USD'),repeat('1',64));RAISE EXCEPTION 'wrong unit accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 rid=public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',p,repeat('1',64));
 IF rid IS NULL THEN RAISE EXCEPTION 'missing receipt';END IF;
 BEGIN PERFORM public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',p,repeat('1',64));RAISE EXCEPTION 'replay accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 c=public.sl11_issue_metric_challenge('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',CURRENT_DATE,CURRENT_DATE);
 PERFORM set_config('test.sl11.pending', (c||jsonb_build_object('observedAt',c->>'issuedAt','valueMinor','0','minorUnitScale',2,'quality','source_reported','receiptId','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','keyId','fixture'))::text,true);
END $test$;
RESET ROLE;
SET LOCAL ROLE authenticated;
DO $$ BEGIN
 IF (SELECT count(id) FROM public.external_metric_receipt WHERE link_id='019a0000-0000-7000-8000-000000000115')<>1 THEN RAISE EXCEPTION 'receipt visibility';END IF;
 IF (SELECT count(*) FROM public.goal WHERE status='completed')<>0 THEN RAISE EXCEPTION 'unexpected automatic goal completion';END IF;
END $$;
SELECT set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12"}',true);
DO $$ BEGIN IF EXISTS(SELECT id FROM public.external_metric_link) OR EXISTS(SELECT id FROM public.external_metric_receipt) THEN RAISE EXCEPTION 'cross-owner leak';END IF; END $$;
SELECT set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111"}',true);
UPDATE public.external_metric_link SET status='revoked' WHERE id='019a0000-0000-7000-8000-000000000115';
DO $$ BEGIN
 BEGIN UPDATE public.external_metric_link SET status='active' WHERE id='019a0000-0000-7000-8000-000000000115';RAISE EXCEPTION 'reactivated';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $$;
RESET ROLE;
SET LOCAL ROLE service_role;
DO $$ BEGIN
 BEGIN PERFORM public.sl11_redeem_verified_metric('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111','019a0000-0000-7000-8000-000000000115',current_setting('test.sl11.pending')::jsonb,repeat('2',64));RAISE EXCEPTION 'revoked receipt accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $$;
RESET ROLE;
SELECT 'SL11 transaction tests PASS' AS status;
ROLLBACK;
