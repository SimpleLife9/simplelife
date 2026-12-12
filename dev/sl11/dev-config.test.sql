BEGIN;
DO $$ BEGIN IF public.sl11_dev_config_v1() IS NOT NULL OR has_function_privilege('authenticated','public.sl11_dev_config_v1()','execute') OR has_table_privilege('service_role','private.sl11_dev_config','update') THEN RAISE EXCEPTION 'default/authority';END IF;END $$;
UPDATE private.sl11_dev_config SET enabled=true,origin='https://fixture-simplelife-inbox-p2-preview.robvg9.workers.dev',expires_at=clock_timestamp()+interval '5 minutes',fixture_auth_user_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' WHERE id;
DO $$ BEGIN IF public.sl11_dev_config_v1()->>'fixtureAuthUserId' IS DISTINCT FROM 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' THEN RAISE EXCEPTION 'fixture gate missing';END IF;END $$;
UPDATE private.sl11_dev_config SET expires_at=clock_timestamp()-interval '1 second' WHERE id;
DO $$ BEGIN IF public.sl11_dev_config_v1() IS NOT NULL THEN RAISE EXCEPTION 'expiry ignored';END IF;END $$;
SELECT 'SL11 DEV configuration PASS' AS status;
ROLLBACK;
