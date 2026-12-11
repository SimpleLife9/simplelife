-- Isolate the existing non-model QA context bridge. No runtime/provider changes.
CREATE TABLE private.aria_dev_qa_profile(owner_user_id uuid PRIMARY KEY REFERENCES public.user_profile(id) ON DELETE CASCADE);
CREATE TABLE private.aria_dev_redemption_budget(day_utc date PRIMARY KEY,used integer NOT NULL CHECK(used BETWEEN 1 AND 5));
ALTER TABLE private.aria_dev_qa_profile ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.aria_dev_redemption_budget ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.aria_dev_qa_profile,private.aria_dev_redemption_budget FROM PUBLIC,anon,authenticated,service_role;
UPDATE private.aria_dev_context_config SET enabled=false WHERE id;
CREATE OR REPLACE FUNCTION public.aria_dev_issue_context_ticket(p_scope text) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $issue$
DECLARE owner_id uuid; ticket text; issued timestamptz;
BEGIN
  IF p_scope IS NULL OR p_scope NOT IN ('tasks','goals','areas','projects','habits') THEN
    RAISE EXCEPTION 'Unsupported scope' USING ERRCODE='22023'; END IF;
  PERFORM 1 FROM private.aria_dev_context_config WHERE id AND enabled FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DEV context disabled' USING ERRCODE='42501'; END IF;
  SELECT p.id INTO owner_id FROM public.user_profile p JOIN private.aria_dev_qa_profile q ON q.owner_user_id=p.id WHERE p.auth_user_id=auth.uid() AND p.account_status='active' FOR SHARE OF p,q;
  IF owner_id IS NULL THEN RAISE EXCEPTION 'Active owner required' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('sl:aria-dev:'||owner_id::text,0));
  issued:=clock_timestamp();
  DELETE FROM private.aria_dev_context_ticket WHERE ticket_hash IN
    (SELECT ticket_hash FROM private.aria_dev_context_ticket WHERE expires_at<issued-interval '1 hour' LIMIT 100 FOR UPDATE SKIP LOCKED);
  IF (SELECT count(*) FROM private.aria_dev_context_ticket WHERE owner_user_id=owner_id AND issued_at>=issued-interval '10 minutes')>=20
    THEN RAISE EXCEPTION 'DEV context request limit' USING ERRCODE='54000'; END IF;
  ticket:=encode(extensions.gen_random_bytes(32),'hex');
  INSERT INTO private.aria_dev_context_ticket(ticket_hash,owner_user_id,scope,issued_at,expires_at)
    VALUES(extensions.digest(ticket,'sha256'),owner_id,p_scope,issued,issued+interval '90 seconds');
  RETURN ticket;
END $issue$;
REVOKE ALL ON FUNCTION public.aria_dev_issue_context_ticket(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_dev_issue_context_ticket(text) TO authenticated;


CREATE OR REPLACE FUNCTION public.aria_dev_redeem_context_ticket(p_ticket text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $redeem$
DECLARE owner_id uuid; selected_scope text; hashed bytea; total integer;
BEGIN
  IF p_ticket IS NULL OR length(p_ticket)<>64 OR p_ticket !~ '^[0-9a-f]{64}$'
    THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM private.aria_dev_context_config WHERE id AND enabled FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DEV context disabled' USING ERRCODE='42501'; END IF;
  hashed:=extensions.digest(p_ticket,'sha256');
  SELECT owner_user_id INTO owner_id FROM private.aria_dev_context_ticket WHERE ticket_hash=hashed;
  IF owner_id IS NULL THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.user_profile p JOIN private.aria_dev_qa_profile q ON q.owner_user_id=p.id WHERE p.id=owner_id AND p.account_status='active' FOR SHARE OF p,q;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('sl:aria-dev:'||owner_id::text,0));
  UPDATE private.aria_dev_context_ticket SET redeemed_at=clock_timestamp()
    WHERE ticket_hash=hashed AND owner_user_id=owner_id AND redeemed_at IS NULL AND revoked_at IS NULL
      AND expires_at>clock_timestamp() RETURNING scope INTO selected_scope;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid context capability' USING ERRCODE='42501'; END IF;
  INSERT INTO private.aria_dev_redemption_budget(day_utc,used) VALUES((clock_timestamp() AT TIME ZONE 'UTC')::date,1) ON CONFLICT(day_utc) DO UPDATE SET used=aria_dev_redemption_budget.used+1 WHERE aria_dev_redemption_budget.used<5;
  IF NOT FOUND THEN RAISE EXCEPTION 'QA daily budget exhausted' USING ERRCODE='54000'; END IF;
  DELETE FROM private.aria_dev_redemption_budget WHERE day_utc<(clock_timestamp() AT TIME ZONE 'UTC')::date-7;
  CASE selected_scope
    WHEN 'tasks' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.task WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL AND status IN ('todo','in_progress','blocked') LIMIT 101) AS items;
    WHEN 'goals' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.goal WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL AND status='active' LIMIT 101) AS items;
    WHEN 'areas' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.life_area WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) AS items;
    WHEN 'projects' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.project WHERE owner_user_id=owner_id AND deleted_at IS NULL AND archived_at IS NULL LIMIT 101) AS items;
    WHEN 'habits' THEN SELECT count(*) INTO total FROM (SELECT 1 FROM public.habit WHERE owner_user_id=owner_id AND status='active' LIMIT 101) AS items;
    ELSE RAISE EXCEPTION 'Invalid scope' USING ERRCODE='42501';
  END CASE;
  RETURN jsonb_build_object('scope',selected_scope,'count',least(total,100),'truncated',total>100);
END $redeem$;
REVOKE ALL ON FUNCTION public.aria_dev_redeem_context_ticket(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.aria_dev_redeem_context_ticket(text) TO anon;
