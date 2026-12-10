-- Only explicitly shared intervals. Never query personal calendar data.
CREATE TABLE public.space_busy_window (
  id uuid PRIMARY KEY,
  space_id uuid NOT NULL,
  profile_id uuid NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  FOREIGN KEY (space_id, profile_id) REFERENCES public.space_member(space_id, profile_id),
  UNIQUE (space_id, profile_id, starts_at, ends_at),
  CHECK (ends_at > starts_at AND ends_at <= starts_at + interval '7 days')
);
CREATE INDEX space_busy_window_calendar ON public.space_busy_window(space_id, starts_at);
ALTER TABLE public.space_busy_window ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.space_busy_window FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.space_busy_window TO authenticated;
CREATE POLICY space_busy_read ON public.space_busy_window FOR SELECT TO authenticated USING (
  public.space_action_allowed(space_id, 'view', 'space', space_id)
  AND EXISTS (SELECT 1 FROM public.space_member m
    WHERE m.space_id=space_busy_window.space_id AND m.profile_id=space_busy_window.profile_id AND m.status='active')
);
CREATE POLICY space_busy_publish ON public.space_busy_window FOR INSERT TO authenticated WITH CHECK (
  public.space_action_allowed(space_id, 'view', 'space', space_id)
  AND profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id = auth.uid())
);
CREATE POLICY space_busy_withdraw ON public.space_busy_window FOR DELETE TO authenticated USING (
  profile_id IN (SELECT id FROM public.user_profile WHERE auth_user_id = auth.uid())
);

-- A revoked member's opt-in availability must not reappear after reinvitation.
CREATE FUNCTION private.withdraw_revoked_member_busy_windows()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 IF OLD.status='active' AND NEW.status='revoked' THEN
  DELETE FROM public.space_busy_window WHERE space_id=NEW.space_id AND profile_id=NEW.profile_id;
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.withdraw_revoked_member_busy_windows() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER space_member_withdraw_busy_on_revoke AFTER UPDATE OF status ON public.space_member
FOR EACH ROW EXECUTE FUNCTION private.withdraw_revoked_member_busy_windows();
