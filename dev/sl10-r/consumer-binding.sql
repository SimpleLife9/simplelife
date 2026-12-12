-- DEV candidate. No production migration or automatic grant.
CREATE TABLE private.aria_consumer_binding_v1(
 owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE,
 grant_id uuid NOT NULL UNIQUE,subject text NOT NULL UNIQUE CHECK(subject ~ '^[0-9a-f]{64}$'),
 scopes text[] NOT NULL CHECK(cardinality(scopes)>0 AND scopes<@ARRAY['none','tasks','goals','areas','projects','habits','agenda']::text[]),
 enabled boolean NOT NULL DEFAULT false,expires_at timestamptz NOT NULL
);
ALTER TABLE private.aria_consumer_binding_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.aria_consumer_binding_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.sl10r_prepare_aria_request(p_auth_user_id uuid,p_scope text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE b private.aria_consumer_binding_v1%ROWTYPE;total integer;context jsonb;
BEGIN
 SELECT x.* INTO b FROM private.aria_consumer_binding_v1 x JOIN public.user_profile p ON p.id=x.owner_user_id JOIN private.aria_dev_qa_profile q ON q.owner_user_id=p.id WHERE p.auth_user_id=p_auth_user_id AND p.account_status='active' AND x.enabled AND x.expires_at>clock_timestamp() AND p_scope=ANY(x.scopes) FOR SHARE OF x,p,q;
 IF NOT FOUND THEN RAISE EXCEPTION 'binding_unavailable' USING ERRCODE='42501';END IF;
 CASE p_scope
 WHEN 'none' THEN context=NULL;
 WHEN 'tasks' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.task WHERE owner_user_id=b.owner_user_id AND deleted_at IS NULL AND archived_at IS NULL AND status IN('todo','in_progress','blocked') LIMIT 101) s;
 WHEN 'goals' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.goal WHERE owner_user_id=b.owner_user_id AND deleted_at IS NULL AND archived_at IS NULL AND status='active' LIMIT 101) s;
 WHEN 'areas' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.life_area WHERE owner_user_id=b.owner_user_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) s;
 WHEN 'projects' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.project WHERE owner_user_id=b.owner_user_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) s;
 WHEN 'agenda' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.calendar_event WHERE owner_user_id=b.owner_user_id AND deleted_at IS NULL AND archived_at IS NULL AND event_status='confirmed' LIMIT 101) s;
 WHEN 'habits' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.habit WHERE owner_user_id=b.owner_user_id AND status='active' LIMIT 101) s;
 ELSE RAISE EXCEPTION 'scope_unavailable' USING ERRCODE='42501'; END CASE;
 IF p_scope<>'none' THEN context=jsonb_build_object('scope',p_scope,'count',least(total,100),'truncated',total>100);END IF;
 RETURN jsonb_build_object('grantId',b.grant_id,'subject',b.subject,'context',context);
END $$;
REVOKE ALL ON FUNCTION public.sl10r_prepare_aria_request(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_prepare_aria_request(uuid,text) TO service_role;
CREATE FUNCTION public.sl10r_revoke_aria_binding() RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 UPDATE private.aria_consumer_binding_v1 b SET enabled=false FROM public.user_profile p WHERE p.id=b.owner_user_id AND p.auth_user_id=auth.uid() AND b.enabled;
 RETURN FOUND;
END $$;
REVOKE ALL ON FUNCTION public.sl10r_revoke_aria_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_revoke_aria_binding() TO authenticated;
