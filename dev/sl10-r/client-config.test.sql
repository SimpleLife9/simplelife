BEGIN;
DO $$ BEGIN IF public.sl10r_dev_client_origin() IS NOT NULL OR has_function_privilege('authenticated','public.sl10r_dev_client_origin()','execute') OR has_table_privilege('service_role','private.sl10r_dev_client_config','update') THEN RAISE EXCEPTION 'default/authority';END IF;END $$;
UPDATE private.sl10r_dev_client_config SET enabled=true,origin='https://fixture-simplelife-inbox-p2-preview.robvg9.workers.dev',expires_at=clock_timestamp()+interval '5 minutes' WHERE id;
DO $$ BEGIN IF public.sl10r_dev_client_origin() IS DISTINCT FROM 'https://fixture-simplelife-inbox-p2-preview.robvg9.workers.dev' THEN RAISE EXCEPTION 'origin unavailable';END IF;END $$;
UPDATE private.sl10r_dev_client_config SET expires_at=clock_timestamp()-interval '1 second' WHERE id;
DO $$ BEGIN IF public.sl10r_dev_client_origin() IS NOT NULL THEN RAISE EXCEPTION 'expiry ignored';END IF;END $$;
SELECT 'SL10R SimpleLife gate PASS' AS status;
ROLLBACK;
