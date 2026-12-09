-- SL-04: explicit habit-pattern feedback and atomic routine order edits.
CREATE TABLE public.habit_pattern_feedback(
 habit_id uuid NOT NULL, owner_user_id uuid NOT NULL, habit_version integer NOT NULL,
 pattern_key text NOT NULL CHECK(char_length(pattern_key) BETWEEN 1 AND 200),
 decision text NOT NULL CHECK(decision IN ('dismissed','confirmed')),
 note text CHECK(char_length(note)<=1000),
 updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(habit_id,habit_version,pattern_key),
 FOREIGN KEY(habit_id,owner_user_id,habit_version) REFERENCES public.habit_revision(habit_id,owner_user_id,version) ON DELETE CASCADE
);
ALTER TABLE public.habit_pattern_feedback ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.habit_pattern_feedback FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.habit_pattern_feedback TO authenticated;
GRANT INSERT(habit_id,owner_user_id,habit_version,pattern_key,decision,note),UPDATE(decision,note) ON public.habit_pattern_feedback TO authenticated;
CREATE POLICY habit_pattern_self ON public.habit_pattern_feedback FOR ALL TO authenticated
 USING(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'))
 WITH CHECK(owner_user_id IN(SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'));
CREATE TRIGGER habit_pattern_touch BEFORE UPDATE ON public.habit_pattern_feedback FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();
-- Use a deferrable uniqueness constraint on active positions via a generated key.
DROP INDEX public.workout_routine_item_position_active;
ALTER TABLE public.workout_routine_item ADD COLUMN active_position integer GENERATED ALWAYS AS (CASE WHEN archived_at IS NULL THEN position ELSE NULL END) STORED;
ALTER TABLE public.workout_routine_item ADD CONSTRAINT workout_routine_item_active_order UNIQUE(routine_id,active_position) DEFERRABLE INITIALLY IMMEDIATE;
CREATE FUNCTION public.reorder_workout_routine(p_routine uuid,p_owner uuid,p_expected uuid[],p_next uuid[]) RETURNS boolean
 LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE actual uuid[];
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.user_profile WHERE id=p_owner AND auth_user_id=auth.uid() AND account_status='active') THEN RAISE EXCEPTION 'Owner unavailable' USING ERRCODE='42501'; END IF;
 PERFORM id FROM public.workout_routine WHERE id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Routine unavailable' USING ERRCODE='42501';END IF;
 PERFORM id FROM public.workout_routine_item WHERE routine_id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL ORDER BY id FOR UPDATE;
 SELECT coalesce(array_agg(id ORDER BY position),'{}'::uuid[]) INTO actual FROM public.workout_routine_item WHERE routine_id=p_routine AND owner_user_id=p_owner AND archived_at IS NULL;
 IF actual IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Routine changed' USING ERRCODE='40001';END IF;
 IF p_next IS NULL OR cardinality(p_next)<>cardinality(actual) OR array_position(p_next,NULL) IS NOT NULL OR NOT(p_next @> actual AND actual @> p_next) THEN RAISE EXCEPTION 'Invalid order' USING ERRCODE='22023';END IF;
 SET CONSTRAINTS public.workout_routine_item_active_order DEFERRED;
 UPDATE public.workout_routine_item i SET position=v.position::integer FROM unnest(p_next) WITH ORDINALITY AS v(id,position) WHERE i.id=v.id AND i.owner_user_id=p_owner AND i.routine_id=p_routine AND i.archived_at IS NULL;
 SET CONSTRAINTS public.workout_routine_item_active_order IMMEDIATE;
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION public.reorder_workout_routine(uuid,uuid,uuid[],uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reorder_workout_routine(uuid,uuid,uuid[],uuid[]) TO authenticated;
CREATE OR REPLACE FUNCTION public.search_personal_records(p_query text,p_limit integer DEFAULT 50)
 RETURNS TABLE(kind text,record_id uuid,title text,detail text,archived boolean,parent_id uuid)
 LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
 WITH owner AS (SELECT id FROM public.user_profile WHERE auth_user_id=(SELECT auth.uid()) AND account_status='active'),
 records AS (
 SELECT 'area'::text AS kind,a.id AS record_id,a.title,coalesce(a.description,'') AS detail,a.archived_at IS NOT NULL AS archived,NULL::uuid AS parent_id FROM public.life_area a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'goal',a.id,a.title,concat_ws(' · ',a.reason,a.expected_result),a.archived_at IS NOT NULL,a.life_area_id FROM public.goal a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'subgoal',a.id,a.title,coalesce(a.expected_result,''),a.archived_at IS NOT NULL OR g.archived_at IS NOT NULL,a.goal_id FROM public.subgoal a JOIN public.goal g ON g.id=a.goal_id JOIN owner o ON o.id=g.owner_user_id WHERE a.deleted_at IS NULL AND g.deleted_at IS NULL
 UNION ALL SELECT 'project',a.id,a.name,coalesce(a.purpose,''),a.archived_at IS NOT NULL,NULL FROM public.project a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'milestone',m.id,m.title,concat_ws(' · ',p.name,m.description),p.archived_at IS NOT NULL,p.id FROM public.project_milestone m JOIN public.project p ON p.id=m.project_id AND p.owner_user_id=m.owner_user_id JOIN owner o ON o.id=m.owner_user_id WHERE p.deleted_at IS NULL
 UNION ALL SELECT 'habit',h.id,h.name,coalesce(h.description,''),h.status='retired',h.area_id FROM public.habit h JOIN owner o ON o.id=h.owner_user_id
 UNION ALL SELECT 'exercise',e.id,e.name,concat_ws(' · ',e.muscle_group,e.description),e.archived_at IS NOT NULL,NULL FROM public.workout_exercise e JOIN owner o ON o.id=e.owner_user_id
 UNION ALL SELECT 'routine',r.id,r.name,coalesce(r.description,''),r.archived_at IS NOT NULL,NULL FROM public.workout_routine r JOIN owner o ON o.id=r.owner_user_id
 UNION ALL SELECT 'workout',s.id,s.title,concat_ws(' · ',s.session_date::text,s.notes),s.status='cancelled',s.routine_id FROM public.workout_session s JOIN owner o ON o.id=s.owner_user_id
 UNION ALL SELECT 'task',a.id,a.action,coalesce(a.description,''),a.archived_at IS NOT NULL,NULL FROM public.task a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'note',a.id,coalesce(nullif(a.title,''),'Nota sin título'),coalesce(a.content,''),a.archived_at IS NOT NULL,NULL FROM public.note_idea a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'list',a.id,a.name,coalesce(a.purpose,''),a.archived_at IS NOT NULL,NULL FROM public.user_list a JOIN owner o ON o.id=a.owner_user_id WHERE a.deleted_at IS NULL
 UNION ALL SELECT 'list_item',a.id,a.content,l.name,l.archived_at IS NOT NULL,l.id FROM public.list_item a JOIN public.user_list l ON l.id=a.list_id JOIN owner o ON o.id=l.owner_user_id WHERE l.deleted_at IS NULL
 )
 SELECT r.kind,r.record_id,r.title,left(r.detail,500),r.archived,r.parent_id FROM records r
 WHERE char_length(btrim(p_query)) BETWEEN 2 AND 100 AND strpos(lower(concat_ws(' ',r.title,r.detail)),lower(btrim(p_query)))>0
 ORDER BY r.archived,r.kind,r.title,r.record_id LIMIT greatest(1,least(coalesce(p_limit,50),50))
$f$;
REVOKE ALL ON FUNCTION public.search_personal_records(text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.search_personal_records(text,integer) TO authenticated;


