-- SimpleLife DEV. Only the signed server adapter can resolve a disabled binding.
CREATE FUNCTION public.sl10r_revoked_binding_v1(p_auth_user_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('grantId',b.grant_id,'subject',b.subject)
 FROM private.aria_consumer_binding_v1 b JOIN public.user_profile p ON p.id=b.owner_user_id
 WHERE p.auth_user_id=p_auth_user_id AND NOT b.enabled
$$;
REVOKE ALL ON FUNCTION public.sl10r_revoked_binding_v1(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.sl10r_revoked_binding_v1(uuid) TO service_role;
