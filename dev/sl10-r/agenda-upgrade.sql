ALTER TABLE private.aria_consumer_binding_v1 DROP CONSTRAINT aria_consumer_binding_v1_scopes_check,
 ADD CONSTRAINT aria_consumer_binding_v1_scopes_check CHECK(cardinality(scopes)>0 AND scopes<@ARRAY['none','tasks','goals','areas','projects','habits','agenda']::text[]);
CREATE OR REPLACE FUNCTION public.sl10r_prepare_aria_request(p_auth_user_id uuid,p_scope text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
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
