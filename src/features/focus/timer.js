export const MODES = ['countdown','stopwatch','focus','break'];
export const MAX_DURATION_MS = 24 * 60 * 60 * 1000;
const MAX_HISTORY = 200;
const time = value => Number.isSafeInteger(value) && value >= 0;
export function initialFocusState() { return {version:1,active:null,history:[]}; }
export function focusStorageKey(profileId) {
  if (typeof profileId !== 'string' || !profileId) throw new Error('Profile required');
  return 'simplelife:focus:v1:' + profileId;
}
export function validSession(s) {
  return !!s && typeof s.id === 'string' && s.id.length>0 && MODES.includes(s.mode)
    && ['running','paused'].includes(s.status) && time(s.startedAt) && time(s.elapsedMs)
    && time(s.anchorAt) && s.anchorAt>=s.startedAt
    && (s.mode==='stopwatch'?s.durationMs===null:time(s.durationMs)&&s.durationMs>0&&s.durationMs<=MAX_DURATION_MS)
    && (s.durationMs===null||s.elapsedMs<=s.durationMs);
}
export function decodeFocusState(raw) {
  if (!raw) return initialFocusState();
  const s=JSON.parse(raw);
  if(s?.version!==1 || !Array.isArray(s.history) || (s.active!==null&&!validSession(s.active))) throw new Error('Invalid saved session');
  const history=s.history.filter(r=>r&&typeof r.id==='string'&&MODES.includes(r.mode)&&time(r.startedAt)&&time(r.endedAt)&&r.endedAt>=r.startedAt&&time(r.elapsedMs)&&['completed','stopped'].includes(r.outcome)).slice(0,MAX_HISTORY);
  return {version:1,active:s.active,history};
}
export function elapsedAt(s,now) {
  if(!s) return 0;
  const elapsed=s.elapsedMs+(s.status==='running'?Math.max(0,now-s.anchorAt):0);
  return s.durationMs===null?elapsed:Math.min(s.durationMs,elapsed);
}
export function remainingAt(s,now) {
  return s?.durationMs===null?elapsedAt(s,now):Math.max(0,(s?.durationMs||0)-elapsedAt(s,now));
}
function finalize(state,now,outcome) {
  const s=state.active;
  if(!s) return state;
  const elapsedMs=elapsedAt(s,now);
  const due=s.durationMs!==null&&elapsedMs>=s.durationMs;
  const endedAt=due&&s.status==='running'?s.anchorAt+(s.durationMs-s.elapsedMs):Math.max(s.startedAt,now);
  const row={id:s.id,mode:s.mode,startedAt:s.startedAt,endedAt,elapsedMs,outcome:due?'completed':outcome};
  if (s.taskId) row.taskId=s.taskId;
  if (s.cycle) row.cycle=s.cycle;
  return {...state,active:null,history:[row,...state.history.filter(r=>r.id!==s.id)].slice(0,MAX_HISTORY)};
}
export function settleFocus(state,now) {
  const s=state.active;
  return s&&s.durationMs!==null&&elapsedAt(s,now)>=s.durationMs?finalize(state,now,'completed'):state;
}
export function focusTransition(state,action,now) {
  if(!time(now)) throw new Error('Invalid clock');
  state=settleFocus(state,now);
  const s=state.active;
  if(action.type==='start'){
    if(s) throw new Error('Finish the current session first');
    const {mode,id}=action;
    const durationMs=mode==='stopwatch'?null:action.durationMs;
    const next={id,mode,durationMs,startedAt:now,anchorAt:now,elapsedMs:0,status:'running'};
    if (typeof action.taskId==='string' && action.taskId) next.taskId=action.taskId;
    if (action.cycle) next.cycle=action.cycle;
    if(!validSession(next)||state.history.some(r=>r.id===id)) throw new Error('Invalid or duplicate session');
    return {...state,active:next};
  }
  if(!s) return state;
  if(action.type==='pause'&&s.status==='running')return {...state,active:{...s,status:'paused',elapsedMs:elapsedAt(s,now),anchorAt:Math.max(s.startedAt,now)}};
  if(action.type==='resume'&&s.status==='paused')return {...state,active:{...s,status:'running',anchorAt:Math.max(s.startedAt,now)}};
  if(action.type==='stop')return finalize(state,now,s.mode==='stopwatch'?'completed':'stopped');
  return state;
}
export function formatDuration(ms,roundUp=false){
  const seconds=Math.max(0,(roundUp?Math.ceil:Math.floor)(ms/1000));
  const h=Math.floor(seconds/3600),m=Math.floor(seconds/60)%60,s=seconds%60;
  return [h,m,s].map(n=>String(n).padStart(2,'0')).join(':');
}
