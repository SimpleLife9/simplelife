-- DEV-only activation; database-owned exact Preview origin and expiry.
-- Replaces bootstrap environment flags, never accepts caller-supplied config.
CREATE TABLE private.sl10r_dev_client_config(id boolean PRIMARY KEY CHECK(id),enabled boolean NOT NULL DEFAULT false,origin text,expires_at timestamptz,CHECK(origin IS NULL OR origin ~ '^https://[a-z0-9-]+-simplelife-inbox-p2-preview[.]robvg9[.]workers[.]dev$'));
ALTER TABLE private.sl10r_dev_client_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.sl10r_dev_client_config FROM PUBLIC,anon,authenticated,service_role;
INSERT INTO private.sl10r_dev_client_config(id) VALUES(true);
CREATE FUNCTION public.sl10r_dev_client_origin() RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT origin FROM private.sl10r_dev_client_config WHERE id AND enabled AND expires_at>clock_timestamp()
$$;
REVOKE ALL ON FUNCTION public.sl10r_dev_client_origin() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_dev_client_origin() TO service_role;