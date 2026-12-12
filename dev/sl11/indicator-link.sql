-- SimpleLife DEV only. Optional pointer, no imported values or new source privileges.
-- Roll back by hiding the selector and revoking access to this table; retain user choices.
CREATE TABLE public.external_metric_indicator (
 id uuid PRIMARY KEY,
 owner_user_id uuid NOT NULL,
 indicator_definition_id uuid NOT NULL,
 unit text NOT NULL,
 FOREIGN KEY(id,owner_user_id) REFERENCES public.external_metric_link(id,owner_user_id) ON DELETE CASCADE,
 FOREIGN KEY(indicator_definition_id,owner_user_id,unit) REFERENCES public.indicator_definition(id,owner_user_id,unit) ON DELETE CASCADE
);
CREATE INDEX external_metric_indicator_owner ON public.external_metric_indicator(owner_user_id,indicator_definition_id,unit);
ALTER TABLE public.external_metric_indicator ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.external_metric_indicator FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,DELETE ON public.external_metric_indicator TO authenticated;
CREATE POLICY metric_indicator_owner ON public.external_metric_indicator FOR ALL TO authenticated
 USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'))
 WITH CHECK (
  owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active')
  AND EXISTS (
   SELECT 1 FROM public.external_metric_link l JOIN public.indicator_definition i ON i.owner_user_id=l.owner_user_id AND i.unit=l.unit
   WHERE l.id=external_metric_indicator.id AND l.owner_user_id=external_metric_indicator.owner_user_id
    AND l.unit=external_metric_indicator.unit AND l.status='active'
    AND i.id=external_metric_indicator.indicator_definition_id AND i.status='active'
  )
 );
