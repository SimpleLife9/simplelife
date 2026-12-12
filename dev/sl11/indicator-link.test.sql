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
INSERT INTO public.indicator_definition(id,owner_user_id,title,unit,method,periodicity) VALUES
('019a0000-0000-7000-8000-000000000121','019a0000-0000-7000-8000-000000000111','Fixture CUP','CUP','Read','daily'),
('019a0000-0000-7000-8000-000000000122','019a0000-0000-7000-8000-000000000111','Fixture USD','USD','Read','daily');
DO $$ DECLARE a uuid='019a0000-0000-7000-8000-000000000111'; l uuid='019a0000-0000-7000-8000-000000000118'; i uuid='019a0000-0000-7000-8000-000000000121';
BEGIN
 IF has_table_privilege('anon','public.external_metric_indicator','SELECT') OR has_table_privilege('authenticated','public.external_metric_indicator','UPDATE') THEN RAISE EXCEPTION 'privilege leak';END IF;
 BEGIN INSERT INTO public.external_metric_indicator VALUES(l,a,'019a0000-0000-7000-8000-000000000122','USD'); RAISE EXCEPTION 'wrong currency';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 INSERT INTO public.external_metric_indicator VALUES(l,a,i,'CUP');
 BEGIN INSERT INTO public.external_metric_indicator VALUES(l,a,i,'CUP');RAISE EXCEPTION 'duplicate';EXCEPTION WHEN unique_violation THEN NULL;END;
 PERFORM set_config('request.jwt.claims','{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb12"}',true);
 IF EXISTS(SELECT 1 FROM public.external_metric_indicator WHERE id=l) THEN RAISE EXCEPTION 'peer read';END IF;
 DELETE FROM public.external_metric_indicator WHERE id=l;
 IF FOUND THEN RAISE EXCEPTION 'peer delete';END IF;
 PERFORM set_config('request.jwt.claims','{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0111"}',true);
 DELETE FROM public.external_metric_indicator WHERE id=l;
 IF NOT FOUND THEN RAISE EXCEPTION 'unlink failed';END IF;
 UPDATE public.external_metric_link SET status='revoked' WHERE id=l;
 BEGIN INSERT INTO public.external_metric_indicator VALUES(l,a,i,'CUP'); RAISE EXCEPTION 'revocation bypass';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
 IF EXISTS(SELECT 1 FROM public.indicator_observation WHERE indicator_definition_id=i) THEN RAISE EXCEPTION 'unexpected observation';END IF;
END $$;
RESET ROLE;
SELECT 'SL11 indicator isolation PASS' status;
ROLLBACK;
