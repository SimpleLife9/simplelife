-- SL-03: append-only decisions for a personal daily focus plan.
-- No task or calendar writes; existing Agenda authorization remains mandatory.
CREATE TABLE public.daily_plan_decision (
  id uuid PRIMARY KEY CHECK ((get_byte(uuid_send(id),6)>>4)=7 AND (get_byte(uuid_send(id),8)&192)=128),
  owner_user_id uuid NOT NULL REFERENCES public.user_profile(id) ON DELETE CASCADE,
  plan_date date NOT NULL,
  revision integer NOT NULL CHECK (revision >= 1),
  previous_revision integer GENERATED ALWAYS AS (CASE WHEN revision > 1 THEN revision-1 ELSE NULL END) STORED,
  decision text NOT NULL CHECK (decision IN ('accepted','rejected','rest','closed')),
  focus_task_id uuid,
  next_task_id uuid,
  later_task_id uuid,
  capacity_minutes integer CHECK (capacity_minutes BETWEEN 0 AND 1440),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE(owner_user_id,plan_date,revision),
  FOREIGN KEY(owner_user_id,plan_date,previous_revision)
    REFERENCES public.daily_plan_decision(owner_user_id,plan_date,revision) ON DELETE CASCADE,
  FOREIGN KEY(focus_task_id,owner_user_id) REFERENCES public.task(id,owner_user_id) ON DELETE SET NULL (focus_task_id),
  FOREIGN KEY(next_task_id,owner_user_id) REFERENCES public.task(id,owner_user_id) ON DELETE SET NULL (next_task_id),
  FOREIGN KEY(later_task_id,owner_user_id) REFERENCES public.task(id,owner_user_id) ON DELETE SET NULL (later_task_id),
  CHECK (focus_task_id IS NULL OR next_task_id IS NULL OR focus_task_id<>next_task_id),
  CHECK (focus_task_id IS NULL OR later_task_id IS NULL OR focus_task_id<>later_task_id),
  CHECK (next_task_id IS NULL OR later_task_id IS NULL OR next_task_id<>later_task_id)
);
ALTER TABLE public.daily_plan_decision ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.daily_plan_decision FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.daily_plan_decision TO authenticated;
GRANT INSERT (id,owner_user_id,plan_date,revision,decision,focus_task_id,next_task_id,later_task_id,capacity_minutes) ON public.daily_plan_decision TO authenticated;
CREATE POLICY daily_plan_read_self ON public.daily_plan_decision FOR SELECT TO authenticated
USING (owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid())));
CREATE POLICY daily_plan_insert_self ON public.daily_plan_decision FOR INSERT TO authenticated
WITH CHECK (
  owner_user_id IN (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()))
  AND (decision <> 'accepted' OR focus_task_id IS NOT NULL)
  AND (decision NOT IN ('rest','closed') OR (focus_task_id IS NULL AND next_task_id IS NULL AND later_task_id IS NULL))
  AND (next_task_id IS NULL OR focus_task_id IS NOT NULL)
  AND (later_task_id IS NULL OR next_task_id IS NOT NULL)
  AND (focus_task_id IS NULL OR EXISTS (SELECT 1 FROM public.task t WHERE t.id=focus_task_id AND t.owner_user_id=daily_plan_decision.owner_user_id AND t.status IN ('todo','in_progress') AND t.archived_at IS NULL AND t.deleted_at IS NULL))
  AND (next_task_id IS NULL OR EXISTS (SELECT 1 FROM public.task t WHERE t.id=next_task_id AND t.owner_user_id=daily_plan_decision.owner_user_id AND t.status IN ('todo','in_progress') AND t.archived_at IS NULL AND t.deleted_at IS NULL))
  AND (later_task_id IS NULL OR EXISTS (SELECT 1 FROM public.task t WHERE t.id=later_task_id AND t.owner_user_id=daily_plan_decision.owner_user_id AND t.status IN ('todo','in_progress') AND t.archived_at IS NULL AND t.deleted_at IS NULL))
);
