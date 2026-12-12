-- SL11 DEV source pins are public keys only; no raw private source key.
-- Explicit, expiring administrative rollout. No client can edit it.
CREATE TABLE private.sl11_dev_config(id boolean PRIMARY KEY CHECK(id),enabled boolean NOT NULL DEFAULT false,origin text,expires_at timestamptz,source_keys jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(source_keys)='object'),fixture_auth_user_id uuid,mode text NOT NULL DEFAULT 'fixture' CHECK(mode IN('fixture','real')),CHECK(origin IS NULL OR origin ~ '^https://[a-z0-9-]+-simplelife-inbox-p2-preview[.]robvg9[.]workers[.]dev$'),CHECK(NOT enabled OR (origin IS NOT NULL AND expires_at IS NOT NULL AND (mode='real' OR fixture_auth_user_id IS NOT NULL))));
ALTER TABLE private.sl11_dev_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.sl11_dev_config FROM PUBLIC,anon,authenticated,service_role;
INSERT INTO private.sl11_dev_config(id) VALUES(true);
CREATE FUNCTION public.sl11_dev_config_v1() RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('origin',origin,'sourceKeys',source_keys,'mode',mode,'fixtureAuthUserId',fixture_auth_user_id) FROM private.sl11_dev_config WHERE id AND enabled AND expires_at>clock_timestamp()
$$;
REVOKE ALL ON FUNCTION public.sl11_dev_config_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl11_dev_config_v1() TO service_role;