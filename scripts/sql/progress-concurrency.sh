#!/usr/bin/env bash
# CI ephemeral database only. Two actual PostgreSQL sessions compete for one owner graph.
set -euo pipefail
db=(docker exec -i supabase_db_simplelife psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres)
tmp=$(mktemp -d)
first_pid=""
second_pid=""
cleanup() {
  if [ -n "$first_pid" ]; then kill "$first_pid" 2>/dev/null || true; fi
  if [ -n "$second_pid" ]; then kill "$second_pid" 2>/dev/null || true; fi
  "${db[@]}" <<'SQL' >/dev/null
DELETE FROM public.task WHERE id IN ('019a0000-0000-7000-8000-000000000701','019a0000-0000-7000-8000-000000000702');
DELETE FROM public.progress_dependency_history WHERE owner_user_id='019a0000-0000-7000-8000-000000000700';
DELETE FROM private.progress_graph_guard WHERE owner_user_id='019a0000-0000-7000-8000-000000000700';
DELETE FROM public.user_profile WHERE id='019a0000-0000-7000-8000-000000000700';
DELETE FROM auth.users WHERE id='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
SQL
  rm -rf "$tmp"
}
trap cleanup EXIT
"${db[@]}" <<'SQL'
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES('cccccccc-cccc-4ccc-8ccc-cccccccccccc','00000000-0000-0000-0000-000000000000','authenticated','authenticated','progress-concurrency@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES('019a0000-0000-7000-8000-000000000700','cccccccc-cccc-4ccc-8ccc-cccccccccccc','Concurrent graph');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES
('019a0000-0000-7000-8000-000000000701','019a0000-0000-7000-8000-000000000700','019a0000-0000-7000-8000-000000000700','A','todo','UTC'),
('019a0000-0000-7000-8000-000000000702','019a0000-0000-7000-8000-000000000700','019a0000-0000-7000-8000-000000000700','B','todo','UTC');
SQL
"${db[@]}" >"$tmp/first.log" 2>&1 <<'SQL' &
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-cccccccccccc',true);
INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000711','019a0000-0000-7000-8000-000000000700','019a0000-0000-7000-8000-000000000701','019a0000-0000-7000-8000-000000000702','confirmed','B before A');
\echo FIRST_EDGE_LOCKED
SELECT pg_sleep(12);
COMMIT;
SQL
first_pid=$!
for i in $(seq 1 100); do
  if grep -q FIRST_EDGE_LOCKED "$tmp/first.log"; then break; fi
  if ! kill -0 "$first_pid" 2>/dev/null; then cat "$tmp/first.log"; exit 1; fi
  sleep 0.1
done
grep -q FIRST_EDGE_LOCKED "$tmp/first.log"
"${db[@]}" >"$tmp/second.log" 2>&1 <<'SQL' &
BEGIN;
SET LOCAL application_name='sl05-progress-race-second';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-cccc-4ccc-8ccc-cccccccccccc',true);
DO $t$ BEGIN
 BEGIN
 INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES('019a0000-0000-7000-8000-000000000712','019a0000-0000-7000-8000-000000000700','019a0000-0000-7000-8000-000000000702','019a0000-0000-7000-8000-000000000701','confirmed','A before B');
 RAISE EXCEPTION 'Concurrent cycle accepted';
 EXCEPTION WHEN check_violation THEN
 IF SQLERRM<>'Circular progress dependency' THEN RAISE;END IF;
 RAISE NOTICE 'Concurrent cycle correctly rejected';
 END;
END $t$;
COMMIT;
SQL
second_pid=$!
observed=0
for i in $(seq 1 30); do
  if [ "$( "${db[@]}" -Atc "SELECT count(*) FROM pg_stat_activity WHERE application_name='sl05-progress-race-second' AND wait_event_type='Lock'" )" = "1" ]; then observed=1; break; fi
  sleep 0.15
done
if [ "$observed" != "1" ]; then cat "$tmp/first.log" "$tmp/second.log"; echo "No overlapping lock wait was observed"; exit 1; fi
wait "$first_pid" || { cat "$tmp/first.log"; exit 1; }; first_pid=""
wait "$second_pid" || { cat "$tmp/second.log"; exit 1; }; second_pid=""
cat "$tmp/first.log" "$tmp/second.log"
grep -q 'Concurrent cycle correctly rejected' "$tmp/second.log"
test "$( "${db[@]}" -Atc "SELECT count(*) FROM public.progress_dependency WHERE owner_user_id='019a0000-0000-7000-8000-000000000700'" )" = "1"
echo 'Concurrent graph: PASS; actual lock wait and cycle rejection verified.'
