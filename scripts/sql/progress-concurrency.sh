#!/usr/bin/env bash
# CI ephemeral database only. Two actual PostgreSQL sessions compete for one owner graph.
set -euo pipefail
db=(docker exec -i supabase_db_simplelife psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres)
tmp=$(mktemp -d)
# Never reuse identities from the seeded database or other test suites.
fixture_sql() {
  node -e 'const {randomUUID}=require("node:crypto");const ids=[randomUUID(),...Array.from({length:5},()=>{const x=randomUUID().split("-");x[2]="7"+x[2].slice(1);return x.join("-")})];console.log(ids.join(" "))'
}
read -r fixture_auth fixture_owner fixture_a fixture_b fixture_edge_a fixture_edge_b <<< "$(fixture_sql)"
# Render all SQL through psql variables (quoted as SQL literals). No user data.
db+=(-v fixture_auth="$fixture_auth" -v fixture_owner="$fixture_owner" -v fixture_a="$fixture_a" -v fixture_b="$fixture_b" -v fixture_edge_a="$fixture_edge_a" -v fixture_edge_b="$fixture_edge_b")
fixture_created=0

first_pid=""
second_pid=""
cleanup() {
  if [ -n "$first_pid" ]; then kill "$first_pid" 2>/dev/null || true; fi
  if [ -n "$second_pid" ]; then kill "$second_pid" 2>/dev/null || true; fi
  if [ "$fixture_created" = "1" ]; then
  "${db[@]}" <<'SQL' >/dev/null
BEGIN;
DELETE FROM public.task WHERE id IN (:'fixture_a',:'fixture_b');
DELETE FROM public.progress_dependency_history WHERE owner_user_id=:'fixture_owner';
DELETE FROM private.progress_graph_guard WHERE owner_user_id=:'fixture_owner';
DELETE FROM public.user_profile WHERE id=:'fixture_owner';
DELETE FROM auth.users WHERE id=:'fixture_auth';
COMMIT;
SQL
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT
"${db[@]}" <<'SQL'
BEGIN;
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) VALUES(:'fixture_auth','00000000-0000-0000-0000-000000000000','authenticated','authenticated',(:'fixture_auth'||'@progress-concurrency.example.invalid'),'',now(),'{"provider":"email","providers":["email"]}','{}');
INSERT INTO public.user_profile(id,auth_user_id,display_name) VALUES(:'fixture_owner',:'fixture_auth','Concurrent graph');
INSERT INTO public.task(id,owner_user_id,created_by_user_id,action,status,time_zone) VALUES
(:'fixture_a',:'fixture_owner',:'fixture_owner','A','todo','UTC'),
(:'fixture_b',:'fixture_owner',:'fixture_owner','B','todo','UTC');
COMMIT;
SQL
fixture_created=1
"${db[@]}" >"$tmp/first.log" 2>&1 <<'SQL' &
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',:'fixture_auth',true);
INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES(:'fixture_edge_a',:'fixture_owner',:'fixture_a',:'fixture_b','confirmed','B before A');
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
SELECT set_config('request.jwt.claim.sub',:'fixture_auth',true);
SELECT set_config('sl05.fixture_owner',:'fixture_owner',true),set_config('sl05.fixture_a',:'fixture_a',true),set_config('sl05.fixture_b',:'fixture_b',true),set_config('sl05.fixture_edge_b',:'fixture_edge_b',true);
DO $t$ BEGIN
 BEGIN
 INSERT INTO public.progress_dependency(id,owner_user_id,dependent_node_id,prerequisite_node_id,status,rationale) VALUES(current_setting('sl05.fixture_edge_b')::uuid,current_setting('sl05.fixture_owner')::uuid,current_setting('sl05.fixture_b')::uuid,current_setting('sl05.fixture_a')::uuid,'confirmed','A before B');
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
test "$( "${db[@]}" -Atc "SELECT count(*) FROM public.progress_dependency WHERE owner_user_id='$fixture_owner'" )" = "1"
echo 'Concurrent graph: PASS; actual lock wait and cycle rejection verified.'
