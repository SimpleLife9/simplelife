ALTER TABLE public.focus_session ADD COLUMN task_id uuid REFERENCES public.task(id) ON DELETE SET NULL;
CREATE INDEX focus_session_task_idx ON public.focus_session(task_id) WHERE task_id IS NOT NULL;
GRANT INSERT(task_id) ON public.focus_session TO authenticated;
CREATE POLICY focus_session_task_owner ON public.focus_session
  AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (
    task_id IS NULL OR EXISTS (
      SELECT 1 FROM public.task t
      WHERE t.id = focus_session.task_id
        AND t.owner_user_id = focus_session.owner_user_id
        AND t.deleted_at IS NULL
    )
  );
